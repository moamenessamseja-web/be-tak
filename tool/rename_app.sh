#!/usr/bin/env bash
# Gives a repository generated from this template its real identity, and a CLEAN .ops/ layer.
# Run it ONCE, before the first APK is installed.
#
#   bash tool/rename_app.sh <package_name> "<Launcher label>" [--org com.example]
#
# What it does (all of it, in one run):
#   1. pubspec.yaml: name -> <package_name>, description -> the launcher label.
#   2. lib/ and test/: every `package:<old>/` import becomes `package:<new>/`.
#   3. Docs the agent reads (AGENTS.md, README.md, README.ar.md, docs/RECIPES.md): the old name is replaced.
#   4. tool/android_label.txt: the launcher label (any language).
#   5. --org (optional): the applicationId prefix in .github/workflows/build-apk.yml.
#   6. .ops/ RESET: the template's own history (PLAN, cards, LEDGER, failure log) is removed and a fresh
#      Arabic PLAN skeleton is written, so the new app starts with ITS OWN plan. seats.json (anonymous
#      seat ids), frozen.txt and .ops/README.md are kept.
#
# package_name: lowercase snake_case (e.g. my_app). The Android applicationId becomes <org>.<package_name>
#               and CANNOT change after an APK was installed on a phone without uninstalling the app.
# All inputs are validated BEFORE anything is written. Requires GNU sed (CI runners, Termux);
# BSD/macOS sed lacks \b — run this in CI or Termux, not macOS.
set -euo pipefail

usage='usage: rename_app.sh <package_name> "<Launcher label>" [--org com.example]'
new="${1:?${usage}}"
label="${2:?${usage}}"
shift 2
org=""
while [ $# -gt 0 ]; do
  case "$1" in
    --org) org="${2:?--org needs a value}"; shift 2 ;;
    *) echo "unknown argument: $1"; exit 2 ;;
  esac
done

# ---- validate everything first; only then mutate ----
[[ "$new" =~ ^[a-z][a-z0-9_]*$ ]] || { echo "package_name must be lowercase snake_case (letters, digits, underscore), got '$new'"; exit 1; }
if [ -n "$org" ]; then
  [[ "$org" =~ ^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$ ]] || { echo "--org must look like com.example"; exit 1; }
fi
label_trim="$(printf '%s' "$label" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
[ -n "$label_trim" ] || { echo "the launcher label must not be empty"; exit 1; }
case "$label" in
  *$'\n'*) echo "the launcher label must be a single line"; exit 1 ;;
  *': '*)  echo "the launcher label must not contain ': ' (it would break the pubspec description)"; exit 1 ;;
esac
[ -f pubspec.yaml ] || { echo "run it from the repository root (pubspec.yaml not found)"; exit 1; }
old="$(sed -n 's/^name:[[:space:]]*//p' pubspec.yaml | sed 's/[[:space:]]*#.*$//' | head -n 1 | tr -d "\"' \r")"
[ -n "$old" ] || { echo "no name in pubspec.yaml"; exit 1; }

if [ "$old" != "$new" ]; then
  sed -i "s/^name:[[:space:]]*.*/name: ${new}/" pubspec.yaml
  grep -rl "package:${old}/" lib test 2>/dev/null | while IFS= read -r f; do sed -i "s#package:${old}/#package:${new}/#g" "$f"; done || true
  # mentions in the docs the agent reads (\b = GNU sed word boundary)
  for f in AGENTS.md README.md README.ar.md docs/RECIPES.md; do
    [ -f "$f" ] && sed -i "s/\b${old}\b/${new}/g" "$f"
  done
fi

# pubspec description (escape \ | & for the sed replacement)
desc_safe="$(printf '%s' "$label_trim" | sed -e 's/[\\|&]/\\&/g')"
sed -i "s|^description:.*|description: ${desc_safe} (built from Flutter-App-Template).|" pubspec.yaml

if [ -f tool/android_label.txt ]; then
  { echo "# The launcher name of the app (first non-comment line). Any language."; printf '%s\n' "$label_trim"; } > tool/android_label.txt
fi

if [ -n "$org" ]; then
  sed -i "s#--org [A-Za-z0-9_.]*#--org ${org}#" .github/workflows/build-apk.yml
fi
org_now="$(sed -n 's/.*--org \([A-Za-z0-9_.]*\).*/\1/p' .github/workflows/build-apk.yml | head -n 1)"

# ---- .ops/ reset: the app starts with its own history, not the template's ----
if [ -d .ops ]; then
  rm -f .ops/tasks/*.md .ops/LEDGER.md
  mkdir -p .ops/tasks
  cat > .ops/PLAN.md <<PLANRESET
# PLAN — ${label_trim}

خطة الموجة الأولى لتطبيق ${new} (حزمة Dart: ${new}). يملأ المقعد المعماري هذه الخطة قبل أول مهمة.

## الهدف
ماذا يجب أن يصل إلى هاتف المالك في هذه الموجة، وكيف يبدو "انتهى" على الشاشة.

## النطاق
- داخل النطاق:
- خارج النطاق (مجمّد بقرار):

## المهام
| المهمة | العنوان | تعتمد على | المسار (lane) | دورات CI |
|---|---|---|---|---|

## القرارات
| القرار | السبب | مجمّد؟ |
|---|---|---|

القواعد: بطاقة واحدة = PR واحد = دورتا CI كحد أقصى. نص البطاقات بالعربية (LANGUAGE_POLICY.md)، والمقاعد بمعرّفاتها المجهولة فقط (seatA، seatB، ...).
PLANRESET
  printf '%s\n' \
    '# سجل موت المقاعد: <timestamp> seat=<id> task=<id> reason=<daily|429|timeout|5xx>' \
    '# الراوتر يتخطى المقعد طوال فترة التهدئة الخاصة به' > .ops/SEAT_FAILURES.log
  echo ".ops/ reset: fresh Arabic PLAN, empty tasks/, reset failure log (seats.json, frozen.txt, README.md kept)"
fi

echo "renamed: ${old} -> ${new}; launcher label: ${label_trim}"
echo "applicationId will be: ${org_now:-<org>}.${new}   (fixed after the first install on a phone)"
echo "تم: الحزمة ${new}، اسم المشغّل ${label_trim}، وطبقة .ops/ نظيفة لتطبيقك."
echo "next: run the pure-Dart tests (or CI), commit on a branch, open a PR, wait for CI."
