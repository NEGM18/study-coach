"""Group-softmax ranker, Caruana ensemble, and Carry-Through Viterbi decoder for Model C."""

import math
from typing import Any

import numpy as np
from scipy.optimize import minimize
from scipy.special import log_softmax, softmax
from sklearn.base import BaseEstimator, ClassifierMixin
from sklearn.isotonic import IsotonicRegression
from sklearn.preprocessing import StandardScaler

from ml_core.schemas import Chunk, Topic, TopicPrediction


def build_group_slices(group_ids: np.ndarray) -> list[tuple[int, int]]:
    """Return contiguous (start, end) pair indices for each chunk group in group_ids."""
    slices: list[tuple[int, int]] = []
    total = len(group_ids)
    pos = 0
    while pos < total:
        gid = int(group_ids[pos])
        start = pos
        while pos < total and int(group_ids[pos]) == gid:
            pos += 1
        slices.append((start, pos))
    return slices


def logits_to_group_probs(
    logits: np.ndarray, slices: list[tuple[int, int]], temperature: float = 1.0
) -> np.ndarray:
    """Apply temperature-scaled softmax within each chunk's candidate topic slice."""
    out = np.empty_like(logits, dtype=np.float64)
    inv_temp = 1.0 / max(1e-6, temperature)
    for start, end in slices:
        out[start:end] = softmax(logits[start:end] * inv_temp)
    return out


def estimator_pair_logits(estimator: Any, x_pairs: np.ndarray) -> np.ndarray:
    """Extract raw candidate log-odds or linear decision scores from a fitted estimator."""
    if hasattr(estimator, "decision_logits"):
        return np.asarray(estimator.decision_logits(x_pairs), dtype=np.float64)
    if hasattr(estimator, "decision_function"):
        return np.asarray(estimator.decision_function(x_pairs), dtype=np.float64)
    probs = np.clip(np.asarray(estimator.predict_proba(x_pairs)[:, 1], dtype=np.float64), 1e-6, 1.0 - 1e-6)
    return np.log(probs / (1.0 - probs))


class GroupSoftmaxLinearRanker(BaseEstimator, ClassifierMixin):
    """Exact listwise multinomial softmax ranker over variable-size candidate groups per chunk."""

    def __init__(self, l2_reg: float = 0.5, max_iter: int = 500) -> None:
        self.l2_reg = l2_reg
        self.max_iter = max_iter
        self.scaler_: StandardScaler | None = None
        self.coef_: np.ndarray | None = None
        self.classes_ = np.array([0, 1], dtype=np.int64)

    def fit(
        self, x_pairs: np.ndarray, y_pair: np.ndarray, group_ids: np.ndarray | None = None
    ) -> "GroupSoftmaxLinearRanker":
        """Fit listwise multinomial cross-entropy weights via L-BFGS-B."""
        self.scaler_ = StandardScaler().fit(x_pairs)
        xs = self.scaler_.transform(x_pairs)
        gids = np.arange(len(y_pair), dtype=np.int64) if group_ids is None else group_ids
        slices = build_group_slices(gids)
        n_groups = float(max(1, len(slices)))
        y_float = y_pair.astype(np.float64)

        def _objective(weights: np.ndarray) -> tuple[float, np.ndarray]:
            scores = xs @ weights
            probs = np.empty_like(scores)
            nll = 0.0
            for start, end in slices:
                lsm = log_softmax(scores[start:end])
                probs[start:end] = np.exp(lsm)
                nll -= float(np.sum(y_float[start:end] * lsm))
            loss = (nll / n_groups) + 0.5 * self.l2_reg * float(np.dot(weights, weights))
            grad = (xs.T @ ((probs - y_float) / n_groups)) + self.l2_reg * weights
            return loss, grad

        res = minimize(
            _objective,
            np.zeros(xs.shape[1], dtype=np.float64),
            jac=True,
            method="L-BFGS-B",
            options={"maxiter": self.max_iter, "ftol": 1e-10, "gtol": 1e-7},
        )
        self.coef_ = np.asarray(res.x, dtype=np.float64)
        return self

    def decision_logits(self, x_pairs: np.ndarray) -> np.ndarray:
        """Return unnormalized linear candidate scores."""
        if self.scaler_ is None or self.coef_ is None:
            raise RuntimeError("GroupSoftmaxLinearRanker must be fitted before scoring.")
        return np.asarray(self.scaler_.transform(x_pairs) @ self.coef_, dtype=np.float64)

    def predict_group_proba(self, x_pairs: np.ndarray, group_ids: np.ndarray) -> np.ndarray:
        """Return per-chunk normalized candidate probabilities."""
        return logits_to_group_probs(self.decision_logits(x_pairs), build_group_slices(group_ids))

    def predict_proba(self, x_pairs: np.ndarray) -> np.ndarray:
        """Fallback binary probability interface for sklearn contract compatibility."""
        sig = 1.0 / (1.0 + np.exp(-np.clip(self.decision_logits(x_pairs), -30.0, 30.0)))
        return np.column_stack([1.0 - sig, sig])


class TopicCaruanaEnsemble(BaseEstimator, ClassifierMixin):
    """Convex OOF-selected ensemble of heterogeneous pairwise topic rankers."""

    def __init__(
        self,
        estimators: dict[str, Any],
        weights: dict[str, float],
        confidence_calibrator: IsotonicRegression | None = None,
    ) -> None:
        self.estimators = estimators
        self.weights = weights
        self.confidence_calibrator = confidence_calibrator
        self.classes_ = np.array([0, 1], dtype=np.int64)

    def predict_group_proba(self, x_pairs: np.ndarray, group_ids: np.ndarray) -> np.ndarray:
        """Compute convex blend of group-normalized candidate probabilities per chunk."""
        if len(x_pairs) == 0:
            return np.zeros(0, dtype=np.float64)
        slices = build_group_slices(group_ids)
        blended = np.zeros(len(x_pairs), dtype=np.float64)
        weight_sum = 0.0
        for name, weight in self.weights.items():
            if weight <= 0.0 or name not in self.estimators:
                continue
            logits = estimator_pair_logits(self.estimators[name], x_pairs)
            blended += float(weight) * logits_to_group_probs(logits, slices)
            weight_sum += float(weight)
        return blended / max(1e-12, weight_sum)

    def predict_proba(self, x_pairs: np.ndarray) -> np.ndarray:
        """Fallback pairwise probability interface when chunk_group_ids are not supplied."""
        if len(x_pairs) == 0:
            return np.zeros((0, 2), dtype=np.float64)
        blended = np.zeros(len(x_pairs), dtype=np.float64)
        weight_sum = 0.0
        for name, weight in self.weights.items():
            if weight <= 0.0 or name not in self.estimators:
                continue
            logits = estimator_pair_logits(self.estimators[name], x_pairs)
            sig = 1.0 / (1.0 + np.exp(-np.clip(logits, -30.0, 30.0)))
            blended += float(weight) * sig
            weight_sum += float(weight)
        pos = np.clip(blended / max(1e-12, weight_sum), 0.0, 1.0)
        return np.column_stack([1.0 - pos, pos])

    def calibrate_top_confidence(self, raw_conf: np.ndarray) -> np.ndarray:
        """Map winning posterior score to calibrated empirical accuracy in [0, 1]."""
        clipped = np.clip(raw_conf, 0.0, 1.0)
        if self.confidence_calibrator is None:
            return clipped
        return np.clip(np.asarray(self.confidence_calibrator.transform(clipped), dtype=np.float64), 0.0, 1.0)


def _smooth_domain_log_probs(
    log_p_mat: np.ndarray,
    p_mat: np.ndarray,
    dom_cols: list[int],
    oth_col: int | None,
    kernel_alpha: float,
) -> np.ndarray:
    """Apply local Gaussian window smoothing across domain topic log-likelihoods only."""
    if kernel_alpha <= 0.0 or not dom_cols:
        return log_p_mat
    out = log_p_mat.copy()
    dom_lp = log_p_mat[:, dom_cols]
    smoothed = np.empty_like(dom_lp)
    t_len = len(log_p_mat)
    for pos in range(t_len):
        w_sum = 0.0
        acc = np.zeros(len(dom_cols), dtype=np.float64)
        for offset in (-2, -1, 1, 2):
            nb = pos + offset
            if 0 <= nb < t_len:
                not_other = 1.0 - (p_mat[nb, oth_col] if oth_col is not None else 0.0)
                weight = math.exp(-0.5 * (offset / 1.35) ** 2) * max(0.1, not_other)
                acc += weight * dom_lp[nb]
                w_sum += weight
        smoothed[pos] = (
            (1.0 - kernel_alpha) * dom_lp[pos] + kernel_alpha * (acc / w_sum) if w_sum > 0.0 else dom_lp[pos]
        )
    out[:, dom_cols] = smoothed
    return out


def _viterbi_and_posteriors(
    emit: np.ndarray, trans: np.ndarray, posterior_temperature: float
) -> tuple[list[int], np.ndarray]:
    """Run exact Viterbi MAP path and Forward-Backward marginal posteriors over a lecture."""
    t_len, n_states = emit.shape
    dp = np.zeros((t_len, n_states), dtype=np.float64)
    back = np.zeros((t_len, n_states), dtype=np.int64)
    dp[0] = emit[0]
    for pos in range(1, t_len):
        scores = dp[pos - 1][:, None] + trans
        back[pos] = np.argmax(scores, axis=0)
        dp[pos] = scores[back[pos], np.arange(n_states)] + emit[pos]

    path = [int(np.argmax(dp[-1]))]
    for pos in range(t_len - 1, 0, -1):
        path.append(int(back[pos, path[-1]]))
    path.reverse()

    fwd = np.zeros((t_len, n_states), dtype=np.float64)
    fwd[0] = log_softmax(emit[0])
    for pos in range(1, t_len):
        mat = fwd[pos - 1][:, None] + trans
        m_max = np.max(mat, axis=0)
        fwd[pos] = log_softmax(m_max + np.log(np.sum(np.exp(mat - m_max[None, :]), axis=0)) + emit[pos])

    bwd = np.zeros((t_len, n_states), dtype=np.float64)
    for pos in range(t_len - 2, -1, -1):
        mat = trans + (emit[pos + 1] + bwd[pos + 1])[None, :]
        m_max = np.max(mat, axis=1)
        bwd[pos] = m_max + np.log(np.sum(np.exp(mat - m_max[:, None]), axis=1))
        bwd[pos] -= np.max(bwd[pos])

    inv_t = 1.0 / max(1e-6, posterior_temperature)
    post = softmax((fwd + bwd) * inv_t, axis=1)
    return path, post


def _decode_lecture_sequence(
    ordered: list[int],
    slices: list[tuple[int, int]],
    pairs: list[tuple[Chunk, Topic]],
    cal_probs: np.ndarray,
    switch_penalty: float,
    local_kernel_alpha: float,
    bookend_other_bonus: float,
    posterior_temperature: float,
) -> tuple[list[Topic], np.ndarray, np.ndarray]:
    """Decode one ordered lecture's topic sequence and posterior pair probabilities."""
    s0, e0 = slices[ordered[0]]
    cand_topics = [pairs[idx][1] for idx in range(s0, e0)]
    dom_cols = [k for k, t in enumerate(cand_topics) if t.name.strip().lower() != "other"]
    oth_col = next((k for k, t in enumerate(cand_topics) if t.name.strip().lower() == "other"), None)

    p_mat = np.vstack([cal_probs[slices[ci][0] : slices[ci][1]] for ci in ordered])
    log_p_mat = _smooth_domain_log_probs(
        np.log(np.clip(p_mat, 1e-9, 1.0)), p_mat, dom_cols, oth_col, local_kernel_alpha
    )
    t_len = len(ordered)

    if not dom_cols:
        inv_t = 1.0 / max(1e-6, posterior_temperature)
        sm = softmax(log_p_mat * inv_t, axis=1)
        best = np.argmax(sm, axis=1)
        return [cand_topics[int(k)] for k in best], sm[np.arange(t_len), best], sm

    d_cnt = len(dom_cols)
    if oth_col is None:
        trans_d = np.full((d_cnt, d_cnt), -switch_penalty, dtype=np.float64)
        np.fill_diagonal(trans_d, 0.0)
        path_d, post_d = _viterbi_and_posteriors(log_p_mat[:, dom_cols], trans_d, posterior_temperature)
        chosen = [cand_topics[dom_cols[st]] for st in path_d]
        confs = np.array([post_d[pos, st] for pos, st in enumerate(path_d)], dtype=np.float64)
        return chosen, confs, post_d

    n_states = 2 * d_cnt
    emit = np.zeros((t_len, n_states), dtype=np.float64)
    for pos in range(t_len):
        bonus = bookend_other_bonus if (pos == 0 or pos == t_len - 1) else 0.0
        emit[pos, :d_cnt] = log_p_mat[pos, dom_cols]
        emit[pos, d_cnt:] = log_p_mat[pos, oth_col] + bonus

    trans = np.full((n_states, n_states), -switch_penalty, dtype=np.float64)
    for d_i in range(d_cnt):
        trans[d_i, d_i] = trans[d_i, d_cnt + d_i] = 0.0
        trans[d_cnt + d_i, d_i] = trans[d_cnt + d_i, d_cnt + d_i] = 0.0

    state_path, post = _viterbi_and_posteriors(emit, trans, posterior_temperature)
    chosen_topics: list[Topic] = []
    confs = np.zeros(t_len, dtype=np.float64)
    cand_posts = np.zeros((t_len, len(cand_topics)), dtype=np.float64)
    for pos, st in enumerate(state_path):
        for d_i, col in enumerate(dom_cols):
            cand_posts[pos, col] = post[pos, d_i]
        cand_posts[pos, oth_col] = float(np.sum(post[pos, d_cnt:]))
        cand_posts[pos] /= max(1e-12, float(np.sum(cand_posts[pos])))
        if st >= d_cnt:
            chosen_topics.append(cand_topics[oth_col])
            confs[pos] = cand_posts[pos, oth_col]
        else:
            chosen_topics.append(cand_topics[dom_cols[st]])
            confs[pos] = cand_posts[pos, dom_cols[st]]
    return chosen_topics, confs, cand_posts


def decode_viterbi_carry_through(
    chunks: list[Chunk],
    chunk_group_ids: np.ndarray,
    pairs: list[tuple[Chunk, Topic]],
    probs: np.ndarray,
    switch_penalty: float = 7.5,
    other_bias: float = 0.4,
    local_kernel_alpha: float = 0.65,
    bookend_other_bonus: float = 1.0,
    posterior_temperature: float = 2.15,
    confidence_calibrator: IsotonicRegression | None = None,
    return_posteriors: bool = False,
) -> list[TopicPrediction] | tuple[list[TopicPrediction], np.ndarray]:
    """Decode winning TopicPrediction per chunk via Carry-Through Viterbi + Forward-Backward."""
    slices = build_group_slices(chunk_group_ids)
    cal_probs = np.empty_like(probs, dtype=np.float64)
    for start, end in slices:
        log_p = np.log(np.clip(probs[start:end], 1e-7, 1.0 - 1e-7))
        if other_bias != 0.0:
            for k, idx in enumerate(range(start, end)):
                if pairs[idx][1].name.strip().lower() == "other":
                    log_p[k] += other_bias
        cal_probs[start:end] = softmax(log_p)

    by_lecture: dict[tuple[int, int], list[int]] = {}
    for ci, chunk in enumerate(chunks):
        by_lecture.setdefault((chunk.course_id, chunk.lecture_id), []).append(ci)

    chosen_map: list[Topic | None] = [None] * len(chunks)
    raw_confs = np.zeros(len(chunks), dtype=np.float64)
    post_pairs = cal_probs.copy()

    for chunk_idxs in by_lecture.values():
        ordered = sorted(
            chunk_idxs,
            key=lambda ci: (chunks[ci].slide_no if chunks[ci].slide_no is not None else ci, ci),
        )
        t_ids = [[pairs[idx][1].topic_id for idx in range(*slices[ci])] for ci in ordered]
        if len(ordered) == 1 or any(ids != t_ids[0] for ids in t_ids):
            for ci in ordered:
                s, e = slices[ci]
                best_k = int(np.argmax(cal_probs[s:e]))
                chosen_map[ci] = pairs[s + best_k][1]
                raw_confs[ci] = float(cal_probs[s + best_k])
            continue

        chosen_seq, conf_seq, post_mat = _decode_lecture_sequence(
            ordered,
            slices,
            pairs,
            cal_probs,
            switch_penalty=switch_penalty,
            local_kernel_alpha=local_kernel_alpha,
            bookend_other_bonus=bookend_other_bonus,
            posterior_temperature=posterior_temperature,
        )
        for pos, ci in enumerate(ordered):
            s, e = slices[ci]
            chosen_map[ci] = chosen_seq[pos]
            raw_confs[ci] = float(conf_seq[pos])
            post_pairs[s:e] = post_mat[pos]

    if confidence_calibrator is not None and len(raw_confs) > 0:
        final_confs = np.clip(
            np.asarray(confidence_calibrator.transform(np.clip(raw_confs, 0.0, 1.0)), dtype=np.float64),
            0.0,
            1.0,
        )
    else:
        final_confs = np.clip(raw_confs, 0.0, 1.0)

    preds = [
        TopicPrediction(
            chunk_id=chunks[ci].chunk_id,
            topic_id=chosen_map[ci].topic_id,  # type: ignore[union-attr]
            confidence=round(float(final_confs[ci]), 4),
        )
        for ci in range(len(chunks))
    ]
    return (preds, post_pairs) if return_posteriors else preds
