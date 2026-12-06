"""Fine-tune Whisper-small on the speech dataset -> speech_model_v1 (issue #48).

The encoder is frozen: stage `cache` runs it once per clip and stores its outputs (float16) for the train
split, a fixed dev subset and the test split. Stage `fit` trains the decoder on those outputs, scores the dev
subset after every epoch and keeps the epoch with the lowest dev CER. The decoder attends only to the encoder
frames that hold audio (plus a margin), in batches of similar length; inference trims the same way. This
makes CPU training possible.

Run:
    python -m ml.speech.scripts.train --config ml/speech/configs/train.yaml --stage cache
    python -m ml.speech.scripts.train --config ml/speech/configs/train.yaml --stage fit
"""

import argparse
import json
import logging
import math
import random
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import yaml

from ml_core.speech.audio import TARGET_SAMPLE_RATE
from ml_core.speech.metrics import error_rates
from ml_core.speech.whisper import (
    encode,
    encoder_frames,
    greedy_decode,
    load_whisper,
    loop_limits,
    prefix_ids,
    read_clip,
    token_budget,
)

LOGGER = logging.getLogger(__name__)
ENCODER_FRAMES = 1500
IGNORE_INDEX = -100


def cache_rows(cfg: dict) -> dict[str, pd.DataFrame]:
    """Manifest rows to cache per split: all of train and test, a fixed random subset of dev."""
    rows = {name: pd.read_json(path, lines=True) for name, path in cfg["manifests"].items()}
    rows["dev"] = rows["dev"].sample(n=min(cfg["dev_subset"], len(rows["dev"])), random_state=cfg["seed"])
    return {name: frame.reset_index(drop=True) for name, frame in rows.items()}


def cache_paths(cfg: dict, split: str) -> tuple[Path, Path, Path]:
    folder = Path(cfg["encoder_cache_dir"])
    return folder / f"{split}.f16", folder / f"{split}.jsonl", folder / f"{split}.progress"


def open_cache(cfg: dict, split: str, rows: int, mode: str) -> np.memmap:
    hidden = load_whisper(cfg["base_model"])[1].config.d_model
    return np.memmap(
        cache_paths(cfg, split)[0], dtype=np.float16, mode=mode, shape=(rows, ENCODER_FRAMES, hidden)
    )


def cache_split(cfg: dict, split: str, frame: pd.DataFrame) -> None:
    """Encoder outputs for every row of `frame`; resumes from the last finished batch."""
    data_path, index_path, progress_path = cache_paths(cfg, split)
    data_path.parent.mkdir(parents=True, exist_ok=True)
    frame.to_json(index_path, orient="records", lines=True, force_ascii=False)
    done = int(progress_path.read_text()) if progress_path.exists() else 0
    store = open_cache(cfg, split, len(frame), "r+" if data_path.exists() else "w+")
    processor, model = load_whisper(cfg["base_model"])
    step = int(cfg["cache_batch_size"])
    for start in range(done, len(frame), step):
        batch = frame.iloc[start : start + step]
        clips = [read_clip(r.audio_path, r.start_s, r.end_s) for r in batch.itertuples()]
        store[start : start + len(batch)] = (
            encode(processor, model, clips, cfg["bf16"]).numpy().astype(np.float16)
        )
        store.flush()
        progress_path.write_text(str(start + len(batch)))
        if (start // step) % 25 == 0:
            LOGGER.info("%s: %d / %d clips encoded", split, start + len(batch), len(frame))
    LOGGER.info("%s: encoder cache complete (%d clips)", split, len(frame))


def check_cache_complete(cfg: dict, split: str, rows: int) -> None:
    """Refuse to train or score on a cache that the `cache` stage did not finish."""
    progress = cache_paths(cfg, split)[2]
    done = int(progress.read_text()) if progress.exists() else 0
    if done != rows:
        raise SystemExit(f"{split}: encoder cache has {done} of {rows} clips; rerun --stage cache")


def label_batch(processor, texts: list[str]) -> tuple[torch.Tensor, torch.Tensor]:
    """Decoder inputs and targets: prefix + text + end; prefix positions are not scored."""
    prefix, eos = prefix_ids(processor), processor.tokenizer.eos_token_id
    sequences = [prefix + processor.tokenizer(t, add_special_tokens=False).input_ids + [eos] for t in texts]
    width = max(len(s) for s in sequences)
    inputs = torch.full((len(sequences), width - 1), eos)
    targets = torch.full((len(sequences), width - 1), IGNORE_INDEX)
    for row, sequence in enumerate(sequences):
        inputs[row, : len(sequence) - 1] = torch.tensor(sequence[:-1])
        targets[row, len(prefix) - 1 : len(sequence) - 1] = torch.tensor(sequence[len(prefix) :])
    return inputs, targets


def score_dev(cfg: dict, processor, model, store: np.memmap, frame: pd.DataFrame) -> dict[str, float]:
    model.eval()
    decoding, hypotheses = cfg["decoding"], []
    for start in range(0, len(frame), int(decoding["batch_size"])):
        batch = frame.iloc[start : start + int(decoding["batch_size"])]
        longest = float((batch["end_s"] - batch["start_s"]).max())
        budget = token_budget(longest, decoding["max_tokens_per_second"], decoding["extra_tokens"])
        frames = encoder_frames(longest, decoding["margin_frames"])
        states = torch.from_numpy(np.asarray(store[start : start + len(batch), :frames], dtype=np.float32))
        with torch.autocast("cpu", dtype=torch.bfloat16, enabled=cfg["bf16"]):
            hypotheses += greedy_decode(processor, model, states, budget, loop_limits(decoding))
    return error_rates(frame["text"].tolist(), hypotheses)


def make_optimizer(cfg: dict, model, total_steps: int):
    settings = cfg["train"]
    params = [p for p in model.model.decoder.parameters() if p.requires_grad]
    optimizer = torch.optim.AdamW(params, lr=settings["learning_rate"], weight_decay=settings["weight_decay"])
    warmup = int(settings["warmup_steps"])

    def scale(step: int) -> float:
        return (
            (step + 1) / warmup
            if step < warmup
            else max(0.0, (total_steps - step) / max(total_steps - warmup, 1))
        )

    return optimizer, torch.optim.lr_scheduler.LambdaLR(optimizer, scale)


def length_batches(durations: np.ndarray, size: int, seed: int) -> list[list[int]]:
    """Batches of clips with similar length (little padding), in a seeded random order."""
    order = np.argsort(durations, kind="stable")
    batches = [sorted(order[start : start + size].tolist()) for start in range(0, len(order), size)]
    random.Random(seed).shuffle(batches)
    return batches


def train_epoch(cfg: dict, processor, model, store, frame, optimizer, scheduler, epoch: int) -> float:
    model.train()
    model.model.encoder.eval()
    durations = (frame["end_s"] - frame["start_s"]).to_numpy()
    losses = []
    for step, index in enumerate(
        length_batches(durations, int(cfg["train"]["batch_size"]), cfg["seed"] + epoch)
    ):
        frames = encoder_frames(float(durations[index].max()), cfg["decoding"]["margin_frames"])
        states = torch.from_numpy(np.asarray(store[index, :frames], dtype=np.float32))
        inputs, targets = label_batch(processor, frame["text"].iloc[index].tolist())
        with torch.autocast("cpu", dtype=torch.bfloat16, enabled=cfg["bf16"]):
            logits = model(encoder_outputs=(states,), decoder_input_ids=inputs).logits
        loss = torch.nn.functional.cross_entropy(
            logits.float().transpose(1, 2), targets, ignore_index=IGNORE_INDEX
        )
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), cfg["train"]["max_grad_norm"])
        optimizer.step()
        scheduler.step()
        optimizer.zero_grad()
        losses.append(loss.item())
        if step % 20 == 0:
            LOGGER.info("epoch %d step %d: loss %.4f", epoch, step, float(np.mean(losses[-20:])))
    return float(np.mean(losses))


def fit(cfg: dict) -> None:
    torch.manual_seed(cfg["seed"])
    rows = {split: pd.read_json(cache_paths(cfg, split)[1], lines=True) for split in ("train", "dev")}
    for split, frame in rows.items():
        check_cache_complete(cfg, split, len(frame))
    stores = {split: open_cache(cfg, split, len(frame), "r") for split, frame in rows.items()}
    processor, model = load_whisper(cfg["base_model"])
    model.model.encoder.requires_grad_(False)
    epochs = int(cfg["train"]["epochs"])
    optimizer, scheduler = make_optimizer(
        cfg, model, epochs * math.ceil(len(rows["train"]) / cfg["train"]["batch_size"])
    )
    log = [{"epoch": 0, "train_loss": None, **score_dev(cfg, processor, model, stores["dev"], rows["dev"])}]
    LOGGER.info("zero-shot dev: %s", log[0])
    best = log[0]["cer"]
    for epoch in range(1, epochs + 1):
        loss = train_epoch(cfg, processor, model, stores["train"], rows["train"], optimizer, scheduler, epoch)
        log.append(
            {
                "epoch": epoch,
                "train_loss": loss,
                **score_dev(cfg, processor, model, stores["dev"], rows["dev"]),
            }
        )
        LOGGER.info("epoch %d: %s", epoch, log[-1])
        if log[-1]["cer"] < best:
            best = log[-1]["cer"]
            model.save_pretrained(cfg["output_dir"])
            processor.save_pretrained(cfg["output_dir"])
            LOGGER.info("saved epoch %d to %s (dev CER %.4f)", epoch, cfg["output_dir"], best)
        pd.DataFrame(log).to_csv(cfg["training_log"], index=False)
    write_training_info(cfg, log)


def write_training_info(cfg: dict, log: list[dict]) -> None:
    best = min(log[1:], key=lambda row: row["cer"])
    info = {"base_model": cfg["base_model"], "best_epoch": best["epoch"], "dev_subset_cer": best["cer"]}
    info |= {
        "dev_subset_wer": best["wer"],
        "seed": cfg["seed"],
        "encoder": "frozen",
        "sample_rate": TARGET_SAMPLE_RATE,
    }
    Path(cfg["output_dir"], "training_info.json").write_text(json.dumps(info, indent=2), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("ml/speech/configs/train.yaml"))
    parser.add_argument("--stage", choices=["cache", "fit"], required=True)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    cfg = yaml.safe_load(args.config.read_text(encoding="utf-8"))
    random.seed(cfg["seed"])
    np.random.seed(cfg["seed"])
    if args.stage == "cache":
        for split, frame in cache_rows(cfg).items():
            cache_split(cfg, split, frame)
    else:
        fit(cfg)


if __name__ == "__main__":
    main()
