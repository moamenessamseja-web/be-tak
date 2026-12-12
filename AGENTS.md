# Agent instructions

**Language policy first:** every human-facing file (README.ar.md, `.ops/PLAN.md`, `.ops/README.md`, the prose of task cards, any new non-technical file — even four lines) is written in **Arabic**. Read `LANGUAGE_POLICY.md`; the `Script check` job enforces it on every PR. Technical files (code, scripts, configs, AGENTS.md, `.agent/**`, RECIPES, commit messages, the English README.md) stay English.

Before any work in this repository, use the central engineering gateway:
1. `git clone --depth 1 https://github.com/moamenessamseja-web/Flutter-Android-Build.git "${TMPDIR:-/tmp}/gateway"` — on Android/Termux there is no `/tmp`; `$TMPDIR` is the writable temp dir. Below, `$GW` is that directory.
2. Read `$GW/.agent/README.md` as the gateway index, then read **Engineering in Charge** fully before any code work, and read `$GW/.agent/RUN.md` for delivery.
3. Activate the matching central skills from `$GW/.skills/` — do not skip them:
   - `engineer-in-charge/SKILL.md`: **always first**, for every code/project task.
   - `flutter-ci-engineering/SKILL.md`: every Flutter/Android build, analyzer, test, APK, CI, workflow, handoff or release task.
   - `design/SKILL.md` and `design/DESIGN.md`: any UI, UX, navigation, RTL/LTR, visual hierarchy, component or Flutter screen work.
   - `agent-orchestration/SKILL.md`: any seats, `.ops/`, task cards, ledger, lanes, probes, cooldowns, failover or multi-agent work.
   Read the references those skills point to when the task needs them. The skills are centralized in the gateway; do not assume they are copied into the app clone.
4. This repository's own memory is in `.agent/` (create it with the gateway's `init_agent.py` if missing). Read it after the gateway. The current gateway `init_agent.py` template includes the existing `.agent/HTTP_ONLY.md` in the generated index automatically. Verify the row exists; if using an older pinned gateway, add it once, never duplicate it.
5. Never assume this project has the same architecture as another one; inspect it first.

## If your harness has no bash/git
Follow the **complete** `.agent/HTTP_ONLY.md` profile instead. It is the HTTP REST equivalent for orientation, read, branch, multi-file commit, PR, CI polling, artifacts and stop gate; do not improvise a different write path. No git? Fetch the gateway files directly (no token, public repo):
`https://raw.githubusercontent.com/moamenessamseja-web/Flutter-Android-Build/main/<path>`
Start with `.agent/README.md`, then `.agent/ACCESS.md`, then `.agent/HTTP_ONLY.md`.
You cannot run the gate scripts in that mode; HTTP_ONLY.md defines the API equivalents. A harness without bash/git is an architect or reviewer seat: it gets the card text pasted in and answers with text; a writer seat does the git work.

## Facts to respect in every target repository
- `.github/workflows/build-apk.yml` calls the gateway's reusable workflow. Keep the Flutter version pinned.
- The two gateway pins move separately ON PURPOSE: `build-apk.yml` matches the gateway's template copy byte by byte (drift-checked; currently v1.1.1), while `ops.yml` follows the released ops tag (currently v1.3.1). Never "unify" them; bumping either is its own card.
- Commit `pubspec.lock` if it exists (the pub cache key uses its hash). If it does not exist yet: dispatch the `Lockfile` dispatcher on this branch (Actions → Lockfile; it commits `pubspec.lock` and refuses `main`), or pin exact versions from the `Resolved dependencies` annotation of a green build.
- The applicationId is fixed by the pubspec `name` (+ `--org`). Decide it BEFORE the first APK is installed on the owner's phone; it cannot change afterwards without uninstalling.
- Work on `agent/<seat>/<task>`, open a PR with the agent's own PAT (a PR opened with `GITHUB_TOKEN` does not start CI; a human PR from the web UI always does). Merge to `main` only after CI is green and the owner accepts.

## Facts of this repository (generated from Flutter-App-Template)
- **First step for a new app: set identity once, before any APK build/install.** With bash, run `bash tool/rename_app.sh <package_name> "<Launcher label>" [--org com.example]`. Without bash/git, create a feature branch and dispatch `.github/workflows/initialize-app.yml` with `package_name`, `launcher_label` and `org`; the full API sequence is in `.agent/HTTP_ONLY.md`. Both paths run the same validated script, rename imports/docs/launcher label, and reset `.ops/`. Ask the owner for the package name and launcher label; do not guess.
- `android/` is NOT committed: the central workflow generates it on every build (`flutter create --platforms=android --project-name <pubspec name> --org <org>`), then `tool/ci_android.sh` applies `tool/android_label.txt` and the features listed in `tool/android_features.txt` (available: `notifications`). Native changes go through that script — `bash tool/ci_android_selftest.sh` dry-runs it on mock fixtures in seconds (the `Script check` job runs it on every PR).
- Layers: `lib/domain` (pure Dart, no Flutter imports), `lib/data` (storage behind an interface), `lib/ui` (strings table Arabic/English, widgets). Strings are getters over one table: write `Text(S.hello)`, never `const Text(S.hello)`.
- Tests: `python3 $GW/.skills/engineer-in-charge/scripts/pure_dart_tests.py .` runs the pure ones in seconds on Linux/macOS. There is no official Dart SDK for Android: on a phone, tests run in CI (or under proot-distro). Widget/plugin tests run only in CI.
- Flutter is pinned in `.github/workflows/build-apk.yml` (3.47.9). Proven plugin versions and the storage/notification/export/language recipes: `docs/RECIPES.md`. The reference app is `moamenessamseja-web/addadi` (tag `phase2-paused-2026-11-16`).
- `.agent/HTTP_ONLY.md` is a byte-identical copy of the gateway file of the same name (drift-checked). The gateway `init_agent.py` copies this profile into every newly bootstrapped project, and its README template indexes it. Verify both the file and index row exist; do not add a duplicate. If either is missing, stop and fix the gateway/template baseline before starting app work.

## The .ops/ coordination layer
- `PLAN.md` (the plan, Arabic), `tasks/T-xx.md` (the card = the prompt = the PR, prose Arabic), `LEDGER.md` (the queue, written by CI only), `seats.json` (**anonymous seat ids only** — seatA, seatB, ...; no model names, no tiers, no capabilities; the owner keeps the mapping privately), `frozen.txt` (paths no task may touch), `SEAT_FAILURES.log` (who died and when).
- Before starting any work: read the LEDGER and take a task from the READY table. The CI publishes it on the `ops-ledger` branch (main is protected): `https://raw.githubusercontent.com/moamenessamseja-web/<app>/ops-ledger/.ops/LEDGER.md`. The cards in `.ops/tasks/` are the source of truth.
- Never write a task card by hand — the architect seat writes it; you update only the front-matter of your own card (state, seat, resume_hint, ci) in your pull request.
- The PR must name its task (`Ops-Task: T-xx` in the body, or the branch `agent/<seat>/T-xx`), touch only the card's lane, touch no frozen path, and update the card. The `Ops / Ops contract gate` job enforces all four. `.ops/**`, `.agent/**` and `pubspec.lock` are always allowed.
- When a seat dies mid-task (quota, timeout), the work is not lost: the branch holds the wip commits and the card holds `resume_hint`. Route the next seat: `python3 $GW/.skills/agent-orchestration/scripts/seat_route.py --task T-xx` (add `--seat <id> --failure daily --record` to log the death). Seats are tried in the registry order, skipping those cooling down.
