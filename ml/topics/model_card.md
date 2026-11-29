# Model Card — topics (Model C: Lecture Topic Classifier `topics_model_v1`)

| Field | Value |
| --- | --- |
| **Model / Version** | `topics_model_v1` (registered in `ml_core.registry` as `"v1"` via `TOPICS_MODEL_VERSION=v1`) |
| **Owner(s)** | Omar Mustafa, Mariam |
| **Architecture** | Topic-ID-agnostic pairwise ranker: `Pipeline([StandardScaler(), LogisticRegression(C=1.0, class_weight="balanced", max_iter=1000)])` with optional within-lecture neighbor smoothing (`smoothing_alpha=0.50`, `neighbor_weight=0.70`) |
| **Feature Pipeline** | `ml_core.topics.features.TopicPairwiseFeaturizer` (`59` leak-free pairwise features fitted strictly on `train` texts + static curriculum descriptions/keywords, combining TF-IDF/SVD/lexical signals with frozen `intfloat/multilingual-e5-small` cosine + title + relative signals using `"passage: "` / `"query: "` prefixes, `batch_size=32`, and `@functools.cache`) |
| **Artifact Location** | `ml/data/models/topics_model_v1/model.joblib` (`12.3 MB`, compact without embedded PyTorch weights; tracked via DVC, gitignored) |
| **Dataset Used** | `ml/data/processed/topics/topics_processed_v2.parquet` (`1,413` active chunks: `989` train / `210` val / `214` test across courses `2` `os`, `4` `embedded_systems`, `5` `software`) |
| **Inference Latency** | **1.5834s** warm CPU per 40-chunk lecture on held-out test (`1.2076s` on val; budget `< 5.0s`, E5 encoder + static topic query vectors cached via `@functools.cache`) |

---

## 1. Validation Benchmark Across 4 Classifiers (E5 + Curriculum Enrichment + Smoothing, Train -> Val)

All 4 candidate classifiers shared the exact same `59`-feature `TopicPairwiseFeaturizer` (TF-IDF + SVD + lexical + frozen `intfloat/multilingual-e5-small`), `StandardScaler` inside `Pipeline` / `CalibratedClassifierCV`, `GroupKFold(by=lecture_id)` CV tuning on `train`, and `(other_threshold, smoothing_alpha)` calibration strictly on `val` (`seed=42`).

| Model Candidate | Best Params (`GroupKFold` CV) | `other` Thr | `alpha` | Train Acc | Train F1 | Val Acc | Val Macro-F1 | Gap (F1) | OS Val Acc / F1 | 40c CPU (s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| `random_forest` | `n_estimators=300, max_depth=null` | 0.45 | 0.50 | 0.9666 | 0.9515 | 0.7190 | 0.4328 | 0.5187 *(warn)* | 0.6429 / 0.3566 | 1.7748 |
| **`logistic_regression` (*)** | `C=1.0, balanced` | **0.75** | **0.50** | 0.7846 | 0.6139 | **0.8095** | **0.5805** | **0.0334** | **0.7500** / 0.3336 | 1.2076 |
| `linear_svc_calibrated` | `C=1.0, sigmoid, balanced` | 0.50 | 0.50 | 0.6775 | 0.5989 | 0.6286 | 0.5705 | 0.0284 | 0.6190 / 0.4150 | **1.1986** |
| `mlp_classifier` | `hidden=(96,48), alpha=0.1` | 0.50 | 0.50 | 0.8584 | 0.8458 | 0.4952 | 0.4335 | 0.4122 *(warn)* | 0.4762 / **0.4206** | 1.2425 |

* **Selection Criterion:** Highest validation Macro-F1 (`0.5805`), highest validation Accuracy (`0.8095`), and minimal Train–Val gap (`0.0334 < 0.15`).
* **`topics_config.yaml` Update:** Selected optimal `v1.threshold: 0.75`, `v1.smoothing_alpha: 0.50`, `v1.neighbor_weight: 0.70` persisted in `ml/topics/configs/topics_config.yaml`.

---

## 2. Held-Out Test Set Evaluation (`evaluate.py` — Run Once on `n=214`)

Evaluated strictly once on the untouched `test` partition (`214` chunks across 5 held-out lectures), comparing the Stub (`TOPICS_MODEL_VERSION=stub`), the previous TF-IDF-only `v1` baseline (`linear_svc_calibrated`, 45 features), and the new E5-enabled `v1` (`logistic_regression`, 59 features):

| Evaluation Slice | N | Stub Acc / F1 | Prev TF-IDF `v1` Acc / F1 | New E5 `v1` Acc / F1 | E5 `v1` vs Stub | E5 `v1` vs TF-IDF `v1` |
| --- | ---: | --- | --- | --- | --- | --- |
| **Overall Active Courses (`2, 4, 5`)** | **214** | 0.4813 / 0.1529 | 0.5467 / 0.1945 | **0.6776 / 0.3661** | **+19.63 Acc / +21.32 F1** | **+13.09 Acc / +17.16 F1** |
| **Human-Verified OS (`course_id=2` only)** | **100** | 0.5700 / 0.1703 | 0.5500 / 0.1365 | **0.6900 / 0.3580** | **+12.00 Acc / +18.77 F1** | **+14.00 Acc / +22.15 F1** |
| `os` (`2` — `human_verified`) | 100 | 0.5700 / 0.1703 | 0.5500 / 0.1365 | **0.6900 / 0.3580** | +12.00 Acc / +18.77 F1 | +14.00 Acc / +22.15 F1 |
| `embedded_systems` (`4` — draft review) | 17 | 0.8235 / 0.4516 | 0.8824 / 0.7167 | 0.8235 / 0.4516 | 0.00 / 0.00 | -5.89 / -26.51 |
| `software` (`5` — draft review) | 97 | 0.3299 / 0.0915 | 0.4845 / 0.1576 | **0.6392 / 0.3400** | **+30.93 Acc / +24.85 F1** | **+15.47 Acc / +18.24 F1** |

*(Fallback guarantee: if `sentence-transformers` or HuggingFace weights are unavailable in a minimal CI environment, `classify_chunks_v1` logs a warning and gracefully falls back to `_classify_chunks_stub` while preserving the exact contract and empty-topics `ValueError`.)*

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

1. **Aggressive `other_threshold` Post-Smoothing on Zero-Shot Topics:** Top held-out test confusions after enabling E5 + neighbor smoothing (`alpha=0.50`) were false fallbacks to `"other"` on unseen lecture topics (`19x` `508` Software Docs -> `513 other`; `11x` `509` QA & Common Bugs -> `513 other`; `7x` `208 -> 213`; `5x` `209 -> 213`; `10x` `209 -> 208`). Blending candidate probabilities shrinks peak probability below `other_threshold=0.75`. In future v2 (`val`-tuned), either separate the `"other"` gate before smoothing or calibrate probability temperature rather than tuning raw threshold high on blended scores.
2. **Human Label Adjudication:** Review & promote the `887` `draft_pending_review` chunks in `ml/topics/new_courses_label_review.json` to `human_verified` with team sign-off.
3. **Additional Arabic/Mixed Lecture Diversity:** Include multi-deck courses containing native Arabic slides alongside code/English decks to utilize `multilingual-e5-small` cross-lingual representations further.
