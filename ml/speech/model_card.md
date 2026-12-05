# Model card: speech (Model B)

*Updated 2026-12-05.*

## What runs in the app

| Step | Function | Status |
| --- | --- | --- |
| Audio prep | `ml_core.speech.audio`: 16 kHz mono, EBU R128 loudness, Silero VAD clips of 1-30 s | done |
| Transcription | `ml_core.speech.predict.transcribe(audio_path) -> list[Segment]` (Gemini, `SPEECH_MODEL_VERSION=stub`) | done |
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

Target: real-time factor <= 0.5. Not measured yet (needs a key and a full recording on staging). Clips are
transcribed four at a time, so even at 10 s per 30 s clip the factor would be about 0.08. Labelling is one
request per 40 segments.

## Fine-tuned Whisper (`speech_model_v1`)

Not trained yet: it needs MGB-3/ArzEn access (#7), lecture recordings (#8) and corrected transcripts (#9, #10).
`ml.speech.scripts.draft_transcripts` and `build_dataset` are ready for when the data arrives; Gemini stays as
the stub and the fallback.
