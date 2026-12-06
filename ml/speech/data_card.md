# Data card — speech (Model B)

| Field | Value |
| --- | --- |
| Owner(s) | Omar Negm (pipeline), Fares (recordings, corrections) |
| Sources (link, license, download date) | **In use:** ArzEn Speech Corpus v1.0 (Hamed et al., 2020): spontaneous Egyptian Arabic–English code-switched interviews recorded at the German University in Cairo, from the cleaned copy at huggingface.co/datasets/marioraafat10/arzen-clean, **CC BY-SA 4.0**, downloaded 2026-12-05, human transcripts. **Not used yet:** MGB-3 (research licence; access not granted), Common Voice Arabic (CC0, needs a Mozilla download), our lectures (need professor permission, issue #8). |
| Final dataset file(s) | `ml/data/processed/speech/speech_train_v1.jsonl`, `speech_dev_v1.jsonl`, `speech_test_v1.jsonl` (DVC) |
| Rows / hours | 5,920 clips, 11.30 h: train 3,143 clips / 5.57 h, dev 1,361 / 2.88 h, test 1,416 / 2.85 h |
| Splits | ArzEn's official speaker-disjoint splits (`split_hint`); other public data -> train; our corrected lectures, when they exist -> dev/test by lecture (`dev_fraction_of_ours: 0.5`) |
| Split rule | No speaker in two splits: train rows whose speaker is in dev/test are dropped (`ml_core.speech.clean.speaker_safe_split`). ArzEn speaker and recording IDs are prefixed `arzen:` |
| Manifest row | audio_path, start_s, end_s, text (`normalize_for_training`), speaker_id (professors are P1, P2, …), lecture_id, source |

Pipeline, all thresholds in `ml/speech/configs/build.yaml`:
1. `ml_core.speech.audio.prepare_audio`: 16 kHz mono FLAC, EBU R128 loudness, VAD clips of 1-30 s (issue #2, merged).
2. `ml.speech.scripts.draft_transcripts` (Colab GPU): Whisper large-v3 drafts -> `speech_pseudo_v1.jsonl` for Fares (issue #3); Whisper-small zero-shot drafts for the CER filter (issue #5).
3. `ml.speech.scripts.build_dataset`: convert sources, then the steps below, then the splits (issues #4, #5).

## Cleaning steps (`ml/speech/cleaning_log.csv`: rows **and hours** in/out per step)

| Step | Rows in → out | Hours in → out |
| --- | --- | --- |
| duration 1–30 s | 6,208 → 5,976 | 11.385 → 11.338 |
| `normalize_for_training` + drop empty text | 5,976 → 5,976 | 11.338 → 11.338 |
| chars/s in [2, 30] | 5,976 → 5,920 | 11.338 → 11.301 |
| zero-shot CER > 0.8 | 5,920 → 5,920 (no drafts file: filter not applied) | 11.301 → 11.301 |

| Step | Rule |
| --- | --- |
| duration | drop clips < 1 s or > 30 s |
| text | `normalize_for_training`, then drop empty text |
| alignment | drop clips with < 2 or > 30 non-space characters per second |
| quality | drop *public* clips whose zero-shot Whisper-small CER is > 0.8 (our lectures are never dropped here) |

## Contract

`ml_core.speech.predict.transcribe(audio_path) -> list[Segment]`: VAD clips, each sent to Gemini (`GEMINI_API_KEY`, model from `GEMINI_MODEL`, default `gemini-2.5-flash`), four at a time, with retries on rate limits, server errors and timeouts. A clip that still fails raises, so a lecture is never saved with a gap. Without a key it returns the ordered speech segments with empty text, so the contract test runs in CI.

## Hand-reviewed segment types (`ml/data/raw/speech/reviews/`, DVC, read-only)

Two recorded lectures (`review_304.csv`, 316 units; `review_305.csv`, 262 units), transcribed and cut into
units of up to 40 words. Each unit has a Gemini label (`llm_label`), a keyword-rules label (`rules_label`) and
the reviewer's type (`label`: CONTENT, ADMIN, CLASSROOM, STUDENT, FILLER). They contain student speech, so they
stay in DVC and are never committed or pasted into a chat; reports contain counts only.

The exports are mojibake (UTF-8 re-read as Latin-1, once in 304 and twice in 305).
`ml_core.speech.clean.repair_mojibake` restores every row when reading; the raw files are not edited.
Results: `ml/speech/segment_types_eval.md` (see `model_card.md`).

## What replaced the people-dependent Week 1–2 tasks

| Task | Replacement | What it does not give us |
| --- | --- | --- |
| #7 MGB-3/ArzEn access | ArzEn from its public CC BY-SA 4.0 copy (no request needed) | MGB-3 (broadcast news) is still not used |
| #8, #46 record lectures | ArzEn's 40 speakers | Lecture-style speech from our professors |
| #3, #9, #47 draft and correct transcripts | ArzEn's human transcripts | Corrections of our own lectures |
| #10, #50 listen to 30 clips | Automated checks: cleaning log above and error categories in `ml/speech/eval_v1.md` | A person listening; nobody listened to these clips |

## Known issues

- **Domain gap:** ArzEn is interviews about everyday life, not lectures. Lecture vocabulary (course terms) is
  rarer, so test scores here are an optimistic estimate for lectures. Our own corrected lectures are still the
  right dev/test set once recorded with permission.
- ArzEn `text` keeps the corpus spelling and punctuation; English words are lowercased by `normalize_for_training`.
- Common Voice is read-speech MSA, not lecture dialect; it is train-only filler when added.
- License: CC BY-SA 4.0 requires attribution (this card) and share-alike for the dataset itself; the trained
  model weights are a separate work.
