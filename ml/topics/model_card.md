# Model Card — topics (Model C: Lecture Topic Classifier `topics_model_v1`)

| Field | Value |
| --- | --- |
| **Model / Version** | `topics_model_v1` (registered in `ml_core.registry` as `"v1"` via `TOPICS_MODEL_VERSION=v1`) |
| **Owner(s)** | Omar Mustafa, Mariam |
| **Architecture** | Topic-ID-agnostic pairwise ranker: `Pipeline([StandardScaler(), LogisticRegression(C=5.0, class_weight="balanced", max_iter=1000)])` with within-lecture neighbor smoothing (`smoothing_alpha=0.50`, `neighbor_weight=0.70`) |
| **Feature Pipeline** | `ml_core.topics.features.TopicPairwiseFeaturizer` (`59` leak-free pairwise features fitted strictly on `train` texts + static curriculum descriptions/keywords, combining TF-IDF/SVD/lexical signals with frozen `intfloat/multilingual-e5-small` cosine + title + relative signals using `"passage: "` / `"query: "` prefixes, `batch_size=32`, and `@functools.cache`) |
| **Artifact Location** | `ml/data/models/topics_model_v1/` (`model.joblib` ~12.3 MB + bundled offline `e5_encoder/` ~488 MB, tracked via DVC, gitignored) |
| **Dataset Used** | `ml/data/processed/topics/topics_processed_v2.parquet` (`1,413` active chunks: `989` train / `210` val / `214` test across courses `2` `os`, `4` `embedded_systems`, `5` `software`) |
| **Inference Latency** | **1.4187s** warm CPU per 40-chunk lecture on held-out test (`1.0890s` on val; budget `< 5.0s`, E5 encoder loaded strictly from bundled `e5_encoder/` with `local_files_only=True` + `@functools.cache`) |

---

## 1. Validation Benchmark Across 4 Classifiers (E5 + Curriculum Enrichment + Smoothing, Train -> Val)

All 4 candidate classifiers shared the exact same `59`-feature `TopicPairwiseFeaturizer` (TF-IDF + SVD + lexical + frozen `intfloat/multilingual-e5-small`), `StandardScaler` inside `Pipeline` / `CalibratedClassifierCV`, `GroupKFold(by=lecture_id)` CV tuning on `train`, and `(other_threshold, smoothing_alpha)` calibration strictly on `val` (`seed=42`).

| Model Candidate | Best Params (`GroupKFold` CV) | `other` Thr | `alpha` | Train Acc | Train F1 | Val Acc | Val Macro-F1 | Gap (F1) | OS Val Acc / F1 | 40c CPU (s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| `random_forest` | `n_estimators=150, max_depth=null` | 0.50 | 0.50 | 0.9636 | 0.9409 | 0.6714 | 0.4086 | 0.5322 *(warn)* | 0.5595 / 0.3180 | 1.4591 |
| **`logistic_regression` (*)** | `C=5.0, balanced` | **0.75** | **0.50** | 0.7806 | 0.6117 | **0.7952** | **0.5756** | **0.0361** | **0.7500** / 0.3336 | 1.0890 |
| `linear_svc_calibrated` | `C=2.0, sigmoid, balanced` | 0.50 | 0.50 | 0.6775 | 0.5938 | 0.6238 | 0.5683 | 0.0255 | 0.6190 / **0.4150** | **1.0482** |
| `mlp_classifier` | `hidden=(96,48), alpha=0.001` | 0.55 | 0.50 | 0.8655 | 0.8498 | 0.4524 | 0.3872 | 0.4626 *(warn)* | 0.4643 / 0.4047 | 1.1294 |

* **Selection Criterion:** Highest validation Macro-F1 (`0.5756`), highest validation Accuracy (`0.7952`), and minimal Train–Val gap (`0.0361 < 0.15`).
* **`topics_config.yaml` Settings:** `v1.threshold: 0.75`, `v1.smoothing_alpha: 0.50`, `v1.neighbor_weight: 0.70`.

---

## 2. Held-Out Test Set Evaluation (`evaluate.py` — Run Once on `n=214`)

Evaluated strictly once on the untouched `test` partition (`214` chunks across 5 held-out lectures), comparing `TOPICS_MODEL_VERSION=stub` vs `TOPICS_MODEL_VERSION=v1` routed via `ml_core/registry.py`.

Because `114` of the `214` test chunks (`courses 4 & 5`) currently have `draft_pending_review` labels rather than adjudicated `human_verified` labels, **the human-verified OS slice (`n=100`) is reported as the headline verified test result**:

| Evaluation Slice | N | Label Status | Stub Acc / Macro-F1 | E5 `v1` Acc / Macro-F1 | `v1` vs Stub |
| --- | ---: | --- | --- | --- | --- |
| **Headline: OS (`course_id=2`)** | **100** | **`human_verified`** | 0.5700 / 0.1703 | **0.6800 / 0.3547** | **+11.00 Acc / +18.44 F1** |
| *Overall Active Courses (`2, 4, 5`)* | *214* | *100 verified + 114 draft* | *0.4813 / 0.1529* | ***0.6729 / 0.3643*** | *+19.16 Acc / +21.14 F1* |
| `embedded_systems` (`course_id=4`) | 17 | `draft_pending_review` | 0.8235 / 0.4516 | 0.8235 / 0.4516 | 0.00 / 0.00 |
| `software` (`course_id=5`) | 97 | `draft_pending_review` | 0.3299 / 0.0915 | **0.6392 / 0.3391** | **+30.93 Acc / +24.76 F1** |

*(Runtime guarantee: `sentence-transformers>=3.0` is declared in the `topics` runtime extra in `pyproject.toml`, and `e5_encoder/` is bundled in `ml/data/models/topics_model_v1/` via DVC so inference runs offline without Hugging Face downloads. If `TOPICS_MODEL_VERSION=v1` is configured and weights, config, or dependencies are missing or broken, `classify_chunks_v1` fails loudly instead of silently degrading to the stub.)*

---

## 3. Zero Data Leakage & Database Alignment Verification

* **Lecture Disjointness (`assert_zero_lecture_overlap`):** `train`, `val`, and `test` share zero `lecture_id` values (`31` decks across courses `2, 4, 5`).
* **Near-Duplicate Barrier (`assert_zero_cross_split_duplicates`):** Zero exact text duplicates or MinHash Jaccard `>= 0.90` pairs across any two splits.
* **Test Isolation:** `ml/topics/scripts/train.py` discards `split == "test"` immediately upon loading `topics_processed_v2.parquet`, verified by bit-identity testing (`test_train_pipeline_never_depends_on_test_split`).
* **Frozen Pretrained E5 Encoders:** `intfloat/multilingual-e5-small` weights are frozen (`batch_size=32`, `"passage: "` / `"query: "` formatting, never fine-tuned on `val`/`test`). Within-lecture neighbor smoothing strictly operates inside individual `(course_id, lecture_id)` slide sequences.
* **Metadata Invariance:** Pairwise features never encode `topic_id`, `chunk_id`, `lecture_id`, `slide_no`, filenames, or `label_source` (`test_pairwise_features_ignore_metadata_and_topic_ids`).
* **DB Migration & Seed Alignment:** New numbered SQL migration `db/migrations/0003_add_embedded_software_topics.sql` and regenerated `db/seed/course_topics_seed.sql` add courses `4` & `5` + their 24 topics while keeping `0001_init.sql` untouched and legacy `ds` (`1`) / `ai` (`3`) intact.

---

## 4. Known Limitations & Data-Backed Next Steps (Model C v2)

1. **Aggressive `other_threshold` Post-Smoothing on Zero-Shot Topics:** Top held-out test confusions after enabling E5 + neighbor smoothing (`alpha=0.50`) were false fallbacks to `"other"` on unseen lecture topics (`19x` `508` Software Docs -> `513 other`; `12x` `509` QA & Common Bugs -> `513 other`; `9x` `209 -> 208`; `7x` `209 -> 213`; `6x` `208 -> 213`). Blending candidate probabilities shrinks peak probability below `other_threshold=0.75`. In future v2 (`val`-tuned), either separate the `"other"` gate before smoothing or calibrate probability temperature rather than tuning raw threshold high on blended scores.
2. **Human Label Adjudication:** Review & promote the `887` `draft_pending_review` chunks (including the `114` test chunks in courses `4` & `5`) in `ml/topics/new_courses_label_review.json` to `human_verified` with team sign-off.
3. **Additional Arabic/Mixed Lecture Diversity:** Include multi-deck courses containing native Arabic slides alongside code/English decks to utilize `multilingual-e5-small` cross-lingual representations further.
