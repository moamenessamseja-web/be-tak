# Flutter App Template

[العربية](README.ar.md) · A template for new Flutter/Android apps, built entirely through CI — no local SDK needed.
Everything reusable (build workflow, agent rules, skills, scripts) lives in the gateway: [Flutter-Android-Build](https://github.com/moamenessamseja-web/Flutter-Android-Build).

## What you get
- A minimal layered app: `lib/domain`, `lib/data`, `lib/ui`; an Arabic/English strings table; RTL by default; tests.
- `Build APK` on every pull request (through the gateway): analyze + tests + a release APK in the run's Artifacts.
- The `.ops/` coordination layer: task cards, lanes, frozen paths and a CI-written ledger — several free AI seats, one repository.
- `tool/rename_app.sh` (identity **and a fresh `.ops/`**), `tool/ci_android.sh` (launcher label, optional native features), `docs/RECIPES.md` (proven plugin versions).

## New app in six steps (phone browser, desktop mode)
1. **Use this template** → create the repository.
2. Set identity once before any build/install: run `bash tool/rename_app.sh <package_name> "<Launcher label>" [--org com.example]` from Termux/a bash seat, or use the `Initialize App` workflow on a feature branch when the seat is HTTP-only. Both paths run the same script and reset `.ops/` for the new app.
3. Give an agent the idea. It reads `AGENTS.md`, and `LANGUAGE_POLICY.md` (human-facing files are written in Arabic).
4. The agent works on `agent/<seat>/<task>` and opens a PR naming its card (`Ops-Task: T-xx`).
5. CI is the judge: `Build APK` + `Ops` + `Script check` must be green.
6. Run page → **Artifacts → android-apk** → unzip → install. The applicationId is fixed after the first install.

## Rules that matter
- `android/` is not committed: CI generates it, then `tool/ci_android.sh` customises it (verified, idempotent injections).
- Pins move separately on purpose: `build-apk.yml` follows the gateway's template copy (drift-checked byte by byte); `ops.yml` follows the released ops tag. Do not "unify" them.
- Seats are anonymous (`seatA`, `seatB`, ...): the owner keeps the seat→model mapping outside the repository.
- Human-facing files are Arabic (`LANGUAGE_POLICY.md`); `README.md` stays the English canonical copy.

License: MIT (`LICENSE`).
