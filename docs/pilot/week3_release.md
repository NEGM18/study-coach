# Day 7 release checklist (W3-20, #109)

Owner: Omar Negm. Day 7 = Tue 2026-12-15. Done when `v0.3.0` is tagged.

## Gate (Week 3 plan)

- [ ] `v0.2.0` tagged on `main` (W3-01)
- [ ] Staging APK on Firebase App Distribution with auth, courses, upload, chunks, summary, quiz, mastery and readiness screens (W3-07 to W3-10)
- [ ] `docs/qa/week3_checklist.md` run on a real Android phone in AR and EN; no open blocker bugs (W3-11)
- [ ] Summaries and quiz questions stored, served by `/api/v1`, and passing
      `uv run python -m evals.lecture_summary --generate` and `uv run python -m evals.quiz_generator --generate` (W3-03, W3-04, W3-06)
- [ ] Study plan re-plans after every quiz attempt on staging (W3-05)
- [ ] `TOPICS_MODEL_VERSION=v1` completed a full day on staging (W3-18)
- [ ] Written decisions on model A's gate and on iOS (W3-12, W3-19)
- [ ] Pilot prep done: 20 students, consent, Play internal testing (W3-19)

## Model switches for production

A model moves to production only when every README 5.4 box is ticked. Fill this in on Day 7:

| Model | Beats stub | DVC + card | Contract tests | Speed | Full staging day | Production version |
| --- | --- | --- | --- | --- | --- | --- |
| A knowledge v2 | | | | | | `stub` unless W3-12 approves and W3-13 passes |
| B speech v1 | | | | | | `stub` unless W3-16 shows it beats Gemini and fits in RAM |
| C topics v1 | yes (0.835 vs 0.400) | | | yes (1.7 s/lecture) | | |

## Release steps

1. Day 7 demo: each pair shows its numbers and the app flow on a real phone on staging.
2. Release PR `release: week-3` from `dev` to `main`; CI green; Amr reviews.
3. Merge, then set the production `*_MODEL_VERSION` values from the table above in Railway production.
4. Tag on the merge commit: `git tag -a v0.3.0 <sha> -m "Week 3 release" && git push origin v0.3.0`.
5. Upload the `0.3.0+n` prod App Bundle to Google Play internal testing.
6. Close W3-20 (#109) with the tag link.
