# Model card: speech (Model B)

*Updated 2026-12-06.*

## What runs in the app

| Step | Function | Status |
| --- | --- | --- |
| Audio prep | `ml_core.speech.audio`: 16 kHz mono, EBU R128 loudness, Silero VAD clips of 1-30 s | done |
| Transcription | `ml_core.speech.predict.transcribe(audio_path) -> list[Segment]` (Gemini, `SPEECH_MODEL_VERSION=stub`) | done |
| Transcription v1 | `ml_core.speech.whisper.transcribe_v1(audio_path)` (fine-tuned Whisper-small, `SPEECH_MODEL_VERSION=v1`) | trained; not serving yet |
| Segment types | `ml_core.speech.segment_type.label_segments(segments) -> list[str]` (Gemini) | new |
| Keep lecture content | `ml_core.speech.segment_type.content_segments(segments, labels)` | new |

The worker transcribes a recording, labels the segments, and passes only CONTENT segments on to Model C
(`classify_chunks`) and quiz generation. Admin talk, classroom management, student questions and fillers stay
out of topic mastery and quizzes.

## Segment-type quality

Gold: the reviewer's type on 578 units from two lectures (`ml/speech/segment_types_eval.md`, regenerate with
`python -m ml.speech.scripts.evaluate_segment_types`).

| Labeller | Accuracy (5 types) | CONTENT F1 | Non-content kept | Content dropped |
| --- | ---: | ---: | ---: | ---: |
| Gemini (`llm_label`) | **0.979** | **0.988** | **6 / 135** | **5 / 443** |
| Keyword rules (`rules_label`) | 0.841 | 0.927 | 36 / 135 | 29 / 443 |
| Keyless fallback (keeps everything) | 0.751 | 0.894 | 135 / 135 | 0 / 443 |

Gemini catches every ADMIN unit (36/36) and every STUDENT unit (80/80). Its main miss is CLASSROOM talk read
as CONTENT (5 of 16), which is the cheapest mistake: it only adds a little noise to Model C's input.

A small TF-IDF classifier trained on one of these lectures and tested on the other scored CONTENT F1 0.90 and
0.94, no better than the rules, so we do not ship a local model until there are more reviewed lectures.

`label_segments` uses a new prompt with the same five definitions. The `llm_label` column came from the
reviewed labelling run; to score the shipped prompt on the same files, set `live_gemini: true` in
`ml/speech/configs/segment_types.yaml` with `GEMINI_API_KEY` set.

## Failure behaviour

- No `GEMINI_API_KEY` (CI, offline): `transcribe` returns segments with empty text and `label_segments` keeps
  every segment.
- With a key: clip transcription retries HTTP 408/429/5xx and timeouts up to 3 times (2 s, then 4 s), then
  raises. Labelling raises `SegmentLabelError` if Gemini fails, stops early or skips a unit. Nothing silently
  degrades.

## Speed

Target: real-time factor <= 0.5 (README 5.4). The Gemini stub is not measured yet (needs a key and a full
recording on staging); clips are transcribed four at a time, so even at 10 s per 30 s clip it would be about
0.08. `speech_model_v1` measured **0.436** on this repo's 4-core CPU (below).

## Fine-tuned Whisper (`speech_model_v1`)

**Data.** ArzEn (Egyptian Arabic-English code-switched interviews, human transcripts, CC BY-SA 4.0), official
speaker-disjoint splits: train 3,143 clips / 5.57 h, dev 1,361 / 2.88 h, test 1,416 / 2.85 h
(`ml/speech/data_card.md`, DVC `ml/data/processed/speech.dvc`). No student or lecture audio.

**Training** (`python -m ml.speech.scripts.train --config ml/speech/configs/train.yaml`, stages `cache` then
`fit`; seed 42).
- Base `openai/whisper-small`. Encoder frozen; its outputs for every clip cached once (float16 memmap).
- Decoder trained 3 epochs: AdamW lr 1e-5, weight decay 0.01, 50 warmup steps then linear decay, batch 16
  grouped by length, gradient clipping 1.0, bfloat16 autocast on CPU. Prefix
  `<|ar|><|transcribe|><|notimestamps|>`; only text tokens are scored.
- The decoder attends only to the encoder frames that hold audio (+0.5 s), at training and inference.
- Best epoch by CER on 300 dev clips is kept. Log: `ml/speech/training_log_v1.csv`.

| Epoch | Train loss | Dev CER | Dev WER |
| ---: | ---: | ---: | ---: |
| 0 (zero-shot) | - | 0.868 | 1.158 |
| 1 | 1.207 | 0.334 | 0.571 |
| 2 | 0.532 | 0.236 | 0.432 |
| **3 (kept)** | 0.385 | **0.229** | 0.439 |

**Decoding.** Greedy, at most 15 tokens per audio second + 10. A transcript whose tail repeats one cycle of up
to 16 tokens more than 4 times is cut to one copy (`loop_max_period`, `loop_max_repeats` in the YAML configs);
this removed all 6 runaway transcripts of the first test run and lowered test CER from 0.211 to 0.191.

**Test results** (all 1,416 test clips, 13 unseen speakers; `ml/speech/eval_v1.md`, regenerate with
`python -m ml.speech.scripts.evaluate --config ml/speech/configs/evaluate.yaml`). CER/WER are corpus-level on
`normalize_for_eval`.

| Model | CER | WER | CER code-switched | CER Arabic-only | English-word recall | Real-time factor |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper-small, zero-shot (same decoding) | 0.550 | 0.789 | 0.586 | 0.425 | 0.037 | 0.458 |
| **`speech_model_v1`** | **0.191** | **0.382** | **0.180** | **0.227** | **0.794** | **0.436** |
| Gemini stub | not run | | | | | |

**Gate (README 5.4).**

| Box | Status |
| --- | --- |
| Beats its stub on the test set | **Open, not scored yet**: needs `GEMINI_API_KEY`. One command scores it on 300 random test clips without the training cache: `python -m ml.speech.scripts.score_gemini_fallback --config ml/speech/configs/score_gemini.yaml` (writes `ml/speech/gemini_vs_v1.md` with the verdict). Beats zero-shot Whisper-small: yes. |
| Weights in DVC with a model card | Yes: `ml/data/models/speech_model_v1.dvc` (0.9 GB) and this card |
| Same contract tests as the stub | Yes: `transcribe_v1` returns the same `Segment` rows from the same VAD clips |
| Speed: at most half the audio's length | Yes on this CPU (0.436); re-measure on the staging worker |
| One full day on staging | Not started |

So `SPEECH_MODEL_VERSION` stays `stub` until the Gemini comparison and the staging day are done.

**Known failures and limits.**
- Domain gap: ArzEn is conversation about daily life, not lectures. Course terms (e.g. "round robin",
  "time quantum") are not in the training data; expect higher error on lectures until our own recordings and
  corrected transcripts (#8, #9, #46, #47) are added.
- Very short clips (1-2 words) are the worst: "elon musk" -> "المسك", "لا." -> "نه". English names are often
  written in Arabic script.
- 98 of the 921 test clips with English lost all of it; 35 Arabic-only clips gained an English word.
- The automated error categories in `eval_v1.md` replace the planned 30-clip listening check (#10, #50); nobody
  has listened to the outputs yet.
- The model is about 0.9 GB (float32); the worker needs about 2 GB RAM with it loaded.
