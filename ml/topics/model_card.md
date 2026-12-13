# Model Card — topics (Model C: Lecture Topic Classifier `topics_model_v1`)

| Field | Value |
| --- | --- |
| **Model / Version** | `topics_model_v1` (registered in `ml_core.registry` as `"v1"` via `TOPICS_MODEL_VERSION=v1`) |
| **Owner(s)** | Omar Mustafa, Mariam |
| **Architecture** | `caruana_viterbi_ensemble`: Caruana greedy (S=50, in-fold OOF) blend `0.30 * group_softmax_ranker + 0.48 * mlp_classifier + 0.22 * logistic_regression` over the pairwise features, decoded per lecture with a Carry-Through Markov Viterbi (`switch_penalty=7.50`, `other_bias=0.40`, `local_kernel_alpha=0.50`, `bookend_other_bonus=1.00`, `posterior_temperature=2.07`) with Forward-Backward posteriors and OOF-fitted Isotonic confidence calibration (`decoder_mode: viterbi_carry_through`; legacy decoder retained via `decoder_mode: legacy`) |
| **Feature Pipeline** | `ml_core.topics.features.TopicPairwiseFeaturizer` (`69` leak-free pairwise features fitted strictly on `train` texts + static curriculum descriptions/keywords, with PDF ligature unfolding, word-boundary keyword matching, structural `"other"` cues, TF-IDF/SVD/lexical signals, and frozen `intfloat/multilingual-e5-small` topic/title/description cosine + relative signals using `"passage: "` / `"query: "` prefixes, `batch_size=32`, and `@functools.cache`) |
| **Artifact Location** | `ml/data/models/topics_model_v1/` (`model.joblib` ~15.3 MB + bundled offline `e5_encoder/` ~465.6 MB, tracked via DVC, gitignored) |
| **Dataset Used** | `ml/data/processed/topics/topics_processed_v2.parquet` (`1,832` active chunks: `1,281` train / `277` val / `274` test across `40` decks in courses `2` `os`, `4` `embedded_systems`, `5` `software`) |
| **Inference Latency** | **0.2827s** warm CPU per 40-chunk lecture (budget `< 5.0s`; the old v1 measured 1.7223s; speed-up from cached regexes and the cached E5 passage encoder) |

---

## 0. `update-model-ml` Upgrade (supersedes the single-LogReg architecture below)

**Forensic fixes:** `L1.2` TF-IDF/SVD fitted before CV (now in-fold); `L3.2` `MLPClassifier` row-level random early stopping leaked across slides of the same lecture (now lecture-grouped); 1-3 slide ghost-topic islands from the old smoother (removed by Carry-Through Viterbi). Dev = 1,558 chunks / 34 lectures, 7-fold course-stratified lecture-grouped CV. Holdout (274 chunks, 6 lectures) was unsealed once and never tuned on. Target-shuffle controls passed (pair ROC-AUC 0.4939; end-to-end shuffled acc 0.1168 vs 0.1341 chance).

### 0.1 7-fold OOF CV on dev

| Model | Chunk Log-Loss | OOF Acc | OOF Macro-F1 | Gap Acc | OS OOF F1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| `0a` honest baseline (unsmoothed LogReg C=0.25) | 1.1113 | 0.6579 | 0.6533 | 0.0749 | - |
| `0b` honest baseline + legacy smoother | 1.1113 | 0.8004 | 0.7357 | 0.0551 | 0.6287 |
| **Upgraded `caruana_viterbi_ensemble`** | - | **0.8639** | **0.8395** | **0.0146** | **0.8061** |

Top-1 ECE in nested OOF: 0.0615 -> 0.0348 after Isotonic.

### 0.2 Single-use holdout (n=274): before vs after

| Model | Acc | Macro-F1 | OS Acc / F1 (n=85) | Log-Loss | Top-1 ECE | Pair AUC | PR-AUC |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| stub | 0.5219 | 0.1521 | 0.4000 / 0.1044 | 2.0722 | - | - | - |
| original v1 | **0.8394** | 0.5133 | **0.8353** / 0.4170 | 0.8348 | 0.2120 | 0.9640 | 0.8437 |
| honest baseline (dev refit) | 0.8102 | 0.4619 | 0.7765 / 0.4003 | 0.9272 | 0.2006 | 0.9574 | 0.8085 |
| **upgraded v1** | 0.8066 [0.7555, 0.8540] | **0.6046** [0.5451, 0.6371] | 0.7412 / **0.5325** | **0.4911** [0.3992, 0.5895] | **0.0855** | **0.9898** | **0.9113** |

Upgraded also: Brier 0.0208 (BSS 0.7096), Pair ECE 0.0100, Software Acc/F1 0.8914 / 0.8250, Embedded 0.1429 / 0.3333 (n=14).

> **Honest reading:** Macro-F1, AUROC, PR-AUC, log-loss and calibration improve clearly. Raw accuracy is slightly *lower* than the original v1 (-0.033; not significant, McNemar p=0.1096, 8 newly right vs 17 previously right), and OS accuracy dropped (0.8353 -> 0.7412, n=85). Embedded (n=14) is very weak and too small to conclude anything. Accuracy gains were not demonstrated on this holdout.

### 0.3 Significance

| Test | Comparison | Delta | p |
| --- | --- | ---: | ---: |
| DeLong pair AUROC | vs original v1 | +0.0258 | 0.003642 |
| DeLong pair AUROC | vs honest baseline | +0.0323 | 0.000653 |
| Nadeau-Bengio 7-fold Macro-F1 | vs honest baseline | +0.2836 | 0.000737 |
| Nadeau-Bengio 7-fold Accuracy | vs honest baseline | +0.0434 | 0.095083 |
| McNemar | vs stub / original v1 / honest baseline | - | 0.0 / 0.1096 / 1.0 |

### 0.4 Drift (PSI) baseline

`psi_baseline.json` holds deduplicated quantile `edges` and empirical `expected_probs` per feature (key `features`), plus `predicted_pair_probability` (reference taken from the final refit model's dev posteriors, so it is in-sample). Holdout vs dev: 25 of 70 signals exceed 0.10 and 16 exceed 0.25. The largest are the discrete `*_rank_norm` features (about 0.87), which depend on topics-per-course and on the holdout's course mix. Treat this as expected course-mix shift, not as a defect. Use per-course baselines in production monitoring.

---

### 0.5 Phase 4 hardening (`ml/topics/scripts/harden.py` → `ml/topics/hardening_report.json`)

No training features/hyperparameters were changed; the shipped artifact is checksum-verified (SHA-256 matches `metadata.json`) and was not rewritten.

- **Target-shuffle negative control (labels permuted within course, in-fold features rebuilt):** Viterbi OOF accuracy `0.106`, macro-F1 `0.058` vs. uniform chance `0.078` / within-course majority `0.198` (real: `0.864`) → **PASS**.
- **Bias/variance:** mean train−OOF accuracy gap `0.0145` (≤ 0.06 ceiling); fold OOF acc `0.864 ± 0.045`. Learning curve val acc `0.830 → 0.857 → 0.863 → 0.864` at 25/50/75/100% of training lectures (plateau: +0.001 from 75→100%), so more of the same data will not help much; fold spread is driven by small lectures/courses.
- **Honest baseline vs upgraded (OOF, n=1558):** single LogReg `0.657 / F1 0.646` → Caruana+Viterbi `0.864 / F1 0.840`. The Viterbi sequence decoder provides most of the gain (unsmoothed blend alone is `0.668`).
- **Weak slices:** gold `other` (n=73) recall `0.70`, F1 `0.15`; topics 205 (recall 0.33), 501 (0.34), 213 `other` (0.58); lecture-large decks `0.842` vs small `0.884`; course 4 has only `118` dev chunks (`6` in val).
- **PSI:** baseline edges are 6-decimal rounded, which mis-bins discrete rank features unless a tolerance is applied (handled in `harden.py`). Self-check dev vs baseline: all 69 features PSI ≤ 0.003. The `predicted_pair_probability` baseline is built from OOF posteriors, so the final in-sample model shows PSI ≈ 2.2 against it; do not use it as an alert on the dev set. Test features vs baseline: 17 warn / 6 alert (max feature PSI 0.64, `domain_max_word_cos`), consistent with the test set's course mix (OS 31%, software 64%).
- **Serving:** 69 features in metadata = featurizer = X width = PSI baseline names; `TopicPrediction(chunk_id, topic_id, confidence)`; deterministic across two runs; bundled E5 encoder present; warm 40-chunk latency p50 `0.24 s`, p95 `0.26 s` (training-time measurement `0.90 s` included cold start).
## 1. Legacy Validation Benchmark Across 4 Classifiers (superseded by the section 0 upgrade) (E5 + Curriculum Enrichment + Normalized Smoothing, Train -> Val)

All 4 candidate classifiers shared the exact same `69`-feature `TopicPairwiseFeaturizer` (TF-IDF + SVD + word-boundary lexical + structural cues + frozen `intfloat/multilingual-e5-small`), `StandardScaler` inside `Pipeline` / `CalibratedClassifierCV`, `GroupKFold(by=lecture_id)` CV tuning on `train`, and `(other_threshold, smoothing_alpha)` calibration strictly on `val` (`seed=42`, `normalize_domain_probs=True`).

| Model Candidate | Best Params (`GroupKFold` CV) | `other` Thr | `alpha` | Train Acc | Train F1 | Val Acc | Val Macro-F1 | Gap (F1) | OS Val Acc / F1 | 40c CPU (s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| `random_forest` | `n_estimators=150, max_depth=10, min_samples_leaf=20, balanced` | 0.00 | 0.75 | 0.8993 | 0.6808 | 0.7942 | 0.4540 | 0.2267 *(warn)* | **0.7128** / 0.4445 | 2.0774 |
| **`logistic_regression` (*)** | `C=0.25, class_weight=null` | **0.00** | **0.75** | 0.8540 | 0.6399 | **0.8123** | **0.5170** | **0.1229** | 0.6915 / 0.4567 | 1.4916 |
| `linear_svc_calibrated` | `C=0.5, sigmoid, class_weight=null` | 0.00 | 0.65 | 0.8454 | 0.6340 | 0.8014 | 0.4879 | 0.1461 | 0.6915 / 0.3991 | **1.3923** |
| `mlp_classifier` | `hidden=(32,16), alpha=1.0` | 0.35 | 0.75 | 0.8400 | 0.6646 | 0.7834 | 0.5020 | 0.1626 *(warn)* | 0.6809 / **0.5016** | 1.4114 |

* **Selection Criterion:** Non-overfitting (`GapF1 <= 0.15`), highest validation Macro-F1 (`0.5170`), highest validation Accuracy (`0.8123`), and low Train–Val gap (`0.1229`).
* **`topics_config.yaml` Settings:** `v1.threshold: 0.00`, `v1.smoothing_alpha: 0.75`, `v1.neighbor_weight: 0.70`, `v1.normalize_domain_probs: true`.

---

## 2. Held-Out Test Set Evaluation (`evaluate.py` — Run Once on `n=274`)

Evaluated strictly once on the untouched `test` partition (`274` chunks across `6` held-out lectures), comparing `TOPICS_MODEL_VERSION=stub` vs `TOPICS_MODEL_VERSION=v1` routed via `ml_core/registry.py`.

Because `189` of the `274` test chunks (`courses 4 & 5`) currently have `draft_pending_review` labels rather than adjudicated `human_verified` labels, **the human-verified OS slice (`n=85`) is reported alongside overall metrics as the headline verified test result**:

| Evaluation Slice | N | Label Status | Stub Acc / Macro-F1 | E5 `v1` Acc / Macro-F1 | `v1` vs Stub |
| --- | ---: | --- | --- | --- | --- |
| **Headline: OS (`course_id=2`)** | **85** | **`human_verified`** | 0.4000 / 0.1044 | **0.8353 / 0.4170** | **+43.53 Acc / +31.26 F1** |
| *Overall Active Courses (`2, 4, 5`)* | *274* | *85 verified + 189 draft* | *0.5219 / 0.1521* | ***0.8394 / 0.5133*** | *+31.75 Acc / +36.12 F1* |
| `embedded_systems` (`course_id=4`) | 14 | `draft_pending_review` | 0.0714 / 0.0256 | **0.4286 / 0.3889** | **+35.72 Acc / +36.33 F1** |
| `software` (`course_id=5`) | 175 | `draft_pending_review` | 0.6171 / 0.2509 | **0.8743 / 0.6718** | **+25.72 Acc / +42.09 F1** |

*(Runtime guarantee: `sentence-transformers>=3.0` is declared in the `topics` runtime extra in `pyproject.toml`, and `e5_encoder/` is bundled in `ml/data/models/topics_model_v1/` via DVC so inference runs offline without Hugging Face downloads. If `TOPICS_MODEL_VERSION=v1` is configured and weights, config, or dependencies are missing or broken, `classify_chunks_v1` fails loudly instead of silently degrading to the stub.)*

---

## 3. Zero Data Leakage & Database Alignment Verification

* **Lecture Disjointness (`assert_zero_lecture_overlap`):** `train`, `val`, and `test` share zero `lecture_id` values (`40` decks across courses `2, 4, 5`).
* **Near-Duplicate Barrier (`assert_zero_cross_split_duplicates`):** Zero exact text duplicates or MinHash Jaccard `>= 0.90` pairs across any two splits.
* **Test Isolation:** `ml/topics/scripts/train.py` discards `split == "test"` immediately upon loading `topics_processed_v2.parquet`, verified by bit-identity testing (`test_train_pipeline_never_depends_on_test_split`).
* **Frozen Pretrained E5 Encoders:** `intfloat/multilingual-e5-small` weights are frozen (`batch_size=32`, `"passage: "` / `"query: "` formatting, never fine-tuned on `val`/`test`). Within-lecture neighbor smoothing strictly operates inside individual `(course_id, lecture_id)` slide sequences, keeps `"other"` local to each slide, and preserves raw domain fallback guards.
* **Metadata Invariance:** Pairwise features never encode `topic_id`, `chunk_id`, `lecture_id`, `slide_no`, filenames, or `label_source` (`test_pairwise_features_ignore_metadata_and_topic_ids`).
* **DB Migration & Seed Alignment:** New numbered SQL migration `db/migrations/0003_add_embedded_software_topics.sql` and regenerated `db/seed/course_topics_seed.sql` add courses `4` & `5` + their 24 topics while keeping `0001_init.sql` untouched and legacy `ds` (`1`) / `ai` (`3`) intact.

---

## 4. Known Limitations & Data-Backed Next Steps (Model C v2)

1. **Remaining Adjacent-Topic & Zero-Shot Course Overlap:** Top held-out test confusions after the `v1` improvements are semantically adjacent lecture boundaries (`8x` `204` CPU Scheduling Algorithms -> `203` Threads and Concurrency; `6x` `402` Programmable Embedded HW/SW Architecture -> `401` Embedded Systems Fundamentals) and short `"other"` title/outline slides in `software` (`8x` `513 other` -> `503` Requirements Engineering; `6x` `513 other` -> `501` SDLC).
2. **Human Label Adjudication:** Review & promote the `1,306` `draft_pending_review` chunks (including the `189` test chunks in courses `4` & `5`) in `ml/topics/new_courses_label_review.json` to `human_verified` with team sign-off.
3. **Additional Arabic/Mixed Lecture Diversity:** Include multi-deck courses containing native Arabic slides alongside code/English decks to utilize `multilingual-e5-small` cross-lingual representations further.

