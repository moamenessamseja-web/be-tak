#!/usr/bin/env bash
# Self-test for tool/ci_android.sh and tool/rename_app.sh on mock fixtures — no Flutter, no network.
# Runs in seconds: locally, in Termux, and in the "Script check" CI job on every PR.
# It proves the injections verify themselves, stay idempotent, and that the rename resets .ops/.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ci_selftest.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PASS=0
ok()   { PASS=$((PASS+1)); echo "PASS: $1"; }
must() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else echo "FAIL: $d"; exit 1; fi; }
must_fail() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "FAIL: $d (unexpected success)"; exit 1; else ok "$d"; fi; }

# ---------- ci_android.sh ----------
A="$WORK/android-case"; mkdir -p "$A/android/app/src/main" "$A/tool"
cp "$HERE/ci_android.sh" "$A/tool/"
cat > "$A/android/app/src/main/AndroidManifest.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="app_template"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
XML
printf '// mock gradle file\n' > "$A/android/app/build.gradle.kts"
printf '%s\n' 'تطبيق الاختبار' > "$A/tool/android_label.txt"
printf '%s\n' 'notifications' > "$A/tool/android_features.txt"
M="$A/android/app/src/main/AndroidManifest.xml"; G="$A/android/app/build.gradle.kts"
(cd "$A" && bash tool/ci_android.sh)
must "label injected"            grep -qF 'android:label="تطبيق الاختبار"' "$M"
must "POST_NOTIFICATIONS added"  grep -q 'POST_NOTIFICATIONS' "$M"
must "boot receiver added"       grep -q 'ScheduledNotificationBootReceiver' "$M"
must "desugaring added"          grep -q 'desugar_jdk_libs' "$G"
must "proguard written"          test -f "$A/android/app/proguard-rules.pro"
must "TypeToken keep present"    grep -q 'com.google.gson.reflect.TypeToken' "$A/android/app/proguard-rules.pro"
must "broad Gson keep removed"   bash -c '! grep -q "keep class com.google.gson.\*\*" "$1"' _ "$A/android/app/proguard-rules.pro"
(cd "$A" && bash tool/ci_android.sh)
[ "$(grep -c 'POST_NOTIFICATIONS' "$M")" = "1" ] || { echo "FAIL: permission duplicated"; exit 1; }
[ "$(grep -c 'android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"' "$M")" = "1" ] || { echo "FAIL: receiver duplicated"; exit 1; }
[ "$(grep -c 'desugar_jdk_libs' "$G")" = "1" ] || { echo "FAIL: desugaring duplicated"; exit 1; }
ok "second run is idempotent"
printf '%s\n' 'تطبيق "اختبار" & <أ>' > "$A/tool/android_label.txt"
(cd "$A" && bash tool/ci_android.sh)
must "hostile label escaped"     grep -qF 'android:label="تطبيق &quot;اختبار&quot; &amp; &lt;أ&gt;"' "$M"
printf '%s\n' 'bogus' > "$A/tool/android_features.txt"
must_fail "unknown feature fails loudly" bash -c 'cd "$1" && bash tool/ci_android.sh' _ "$A"
printf '%s\n' 'notifications' > "$A/tool/android_features.txt"
E="$WORK/empty"; mkdir -p "$E/tool"; cp "$HERE/ci_android.sh" "$E/tool/"
must_fail "missing manifest fails loudly" bash -c 'cd "$1" && bash tool/ci_android.sh' _ "$E"

# ---------- rename_app.sh ----------
R="$WORK/rename-case"; mkdir -p "$R/lib" "$R/test" "$R/docs" "$R/tool" "$R/.github/workflows" "$R/.ops/tasks"
cp "$HERE/rename_app.sh" "$R/tool/"
cat > "$R/pubspec.yaml" <<'PS'
name: app_template
description: Flutter app (generated from Flutter-App-Template).
publish_to: none
version: 1.0.0+1
PS
printf "import 'package:app_template/app.dart';\n" > "$R/lib/main.dart"
printf "import 'package:app_template/data/storage.dart';\n" > "$R/test/a_test.dart"
for f in AGENTS.md README.md README.ar.md docs/RECIPES.md; do printf 'app_template app_template\n' > "$R/$f"; done
printf '%s\n' '# comment' 'App Template' > "$R/tool/android_label.txt"
printf 'jobs:\n  android:\n    with:\n      scaffold_args: "--org com.moamen"\n' > "$R/.github/workflows/build-apk.yml"
printf 'old template plan\n' > "$R/.ops/PLAN.md"
printf 'card\n' > "$R/.ops/tasks/T-01.md"; printf 'card\n' > "$R/.ops/tasks/T-02.md"
printf 'stale ledger\n' > "$R/.ops/LEDGER.md"
printf '{"version":2,"seats":["seatA","seatB"]}\n' > "$R/.ops/seats.json"
printf 'lib/app.dart\n' > "$R/.ops/frozen.txt"
printf '# ops readme\n' > "$R/.ops/README.md"
printf '2026-12-01T00:00:00Z seat=seatA task=T-01 reason=daily\n' > "$R/.ops/SEAT_FAILURES.log"
(cd "$R" && bash tool/rename_app.sh my_app "عدّادي" --org com.example)
must "pubspec name set"          grep -q '^name: my_app' "$R/pubspec.yaml"
must "pubspec description set"   grep -q 'عدّادي' "$R/pubspec.yaml"
must "lib imports rewritten"     grep -q 'package:my_app/' "$R/lib/main.dart"
must "test imports rewritten"    grep -q 'package:my_app/' "$R/test/a_test.dart"
must_fail "no old imports left"  grep -rq 'package:app_template/' "$R/lib" "$R/test"
must "docs renamed (en)"         grep -q 'my_app' "$R/README.md"
must "docs renamed (ar)"         grep -q 'my_app' "$R/README.ar.md"
must "launcher label set"        bash -c '[ "$(sed -n 2p "$1")" = "عدّادي" ]' _ "$R/tool/android_label.txt"
must "org set in workflow"       grep -q -- '--org com.example' "$R/.github/workflows/build-apk.yml"
must "old cards removed"         bash -c '[ -z "$(find "$1/.ops/tasks" -name "*.md")" ]' _ "$R"
must "stale LEDGER removed"      bash -c '[ ! -f "$1/.ops/LEDGER.md" ]' _ "$R"
must "fresh PLAN is Arabic"      grep -q 'خطة الموجة' "$R/.ops/PLAN.md"
must "fresh PLAN names the app"  grep -q 'my_app' "$R/.ops/PLAN.md"
must "seats.json kept"           grep -q 'seatA' "$R/.ops/seats.json"
must "frozen.txt kept"           grep -q 'lib/app.dart' "$R/.ops/frozen.txt"
must "failure log reset"         bash -c '! grep -q "reason=daily" "$1/.ops/SEAT_FAILURES.log"' _ "$R"
must_fail "empty label rejected"     bash -c 'cd "$1" && bash tool/rename_app.sh other_app "   "' _ "$R"
must_fail "bad package rejected"     bash -c 'cd "$1" && bash tool/rename_app.sh Bad-Name "x"' _ "$R"
must_fail "bad org rejected"         bash -c 'cd "$1" && bash tool/rename_app.sh other_app "x" --org NOT-ORG' _ "$R"
must "bad org left name untouched"   grep -q '^name: my_app' "$R/pubspec.yaml"
(cd "$R" && bash tool/rename_app.sh my_app "عدّادي" --org com.example)
must "rename is repeatable"      grep -q '^name: my_app' "$R/pubspec.yaml"

echo "tool self-test: $PASS passed, 0 failed"
