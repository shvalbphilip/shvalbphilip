# Sprint state (for resuming work)

- T0: 2026-12-02 23:27 UTC · Feature freeze: 06:27 UTC · Deadline: 07:27 UTC (2026-12-03)
- Product: **Tipa / טיפה** — native SwiftUI iPhone app (iOS 26, Liquid Glass). One product serving both goals.
- Build/test loop: no Mac is attached to this session, so every build and simulator run happens on GitHub Actions
  (`.github/workflows/tipa-ios.yml`, `macos-26`, Xcode 26.6, iPhone 17 Pro / iOS 26.5 simulator).
  CI commits screenshots + test summary back to `Tipa/evidence/`.
- How to check a run: `gh api repos/<owner>/<repo>/actions/runs?per_page=1&branch=<branch>` then job logs.
- Rule: a feature is "done" only when a unit or UI test in CI exercises it. See `features.json`.
- CI layout: 4 parallel macOS jobs (unit, ui-a, ui-b, demo) + a publish job that commits `Tipa/evidence/` back with `[skip ci]`. Always `git pull --no-rebase` before pushing.
- Open item: StoreKit test products never load on the CI simulator (tried two config formats, ad-hoc signing, not starting the store in the test host). The test now skips with an explicit message; verify the purchase locally in Xcode.
- Demo data is invented. Do not put real personal figures in this public repository.
