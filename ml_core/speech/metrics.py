"""Word and character error rates for Model B, with error counts by kind (issues #49, #50)."""

from collections.abc import Sequence

from ml_core.text_normalize import normalize_for_eval


def edit_counts(reference: Sequence[str], hypothesis: Sequence[str]) -> tuple[int, int, int]:
    """(substitutions, deletions, insertions) of a minimum-edit alignment of two token lists."""
    rows, cols = len(reference) + 1, len(hypothesis) + 1
    cost = [[0] * cols for _ in range(rows)]
    for i in range(rows):
        cost[i][0] = i
    for j in range(cols):
        cost[0][j] = j
    for i in range(1, rows):
        for j in range(1, cols):
            same = reference[i - 1] == hypothesis[j - 1]
            cost[i][j] = min(cost[i - 1][j] + 1, cost[i][j - 1] + 1, cost[i - 1][j - 1] + (not same))
    subs = dels = ins = 0
    i, j = len(reference), len(hypothesis)
    while i > 0 or j > 0:
        if i > 0 and j > 0 and cost[i][j] == cost[i - 1][j - 1] + (reference[i - 1] != hypothesis[j - 1]):
            subs += reference[i - 1] != hypothesis[j - 1]
            i, j = i - 1, j - 1
        elif i > 0 and cost[i][j] == cost[i - 1][j] + 1:
            dels, i = dels + 1, i - 1
        else:
            ins, j = ins + 1, j - 1
    return subs, dels, ins


def error_rates(references: Sequence[str], hypotheses: Sequence[str]) -> dict[str, float]:
    """Corpus WER and CER (total edits / total reference length) on normalize_for_eval text."""
    totals = {"word_edits": 0, "words": 0, "char_edits": 0, "chars": 0, "subs": 0, "dels": 0, "ins": 0}
    for reference, hypothesis in zip(references, hypotheses, strict=True):
        ref, hyp = normalize_for_eval(reference), normalize_for_eval(hypothesis)
        subs, dels, ins = edit_counts(ref.split(), hyp.split())
        totals["word_edits"] += subs + dels + ins
        totals["words"] += len(ref.split())
        totals["subs"], totals["dels"], totals["ins"] = (
            totals["subs"] + subs,
            totals["dels"] + dels,
            totals["ins"] + ins,
        )
        totals["char_edits"] += sum(edit_counts(list(ref), list(hyp)))
        totals["chars"] += len(ref)
    return {
        "wer": totals["word_edits"] / max(totals["words"], 1),
        "cer": totals["char_edits"] / max(totals["chars"], 1),
        "substitutions": totals["subs"],
        "deletions": totals["dels"],
        "insertions": totals["ins"],
        "words": totals["words"],
    }
