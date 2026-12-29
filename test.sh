#!/bin/bash
# Builds the app, then runs the parts of its self-check side by side. Nothing is opened, copied or sent.
set -euo pipefail
cd "$(dirname "$0")"
build="${1:-$PWD/build}"
bash build.sh "$build"
app="$build/DachsRun.app/Contents/MacOS/DachsRun"
jobs=()
for part in search calc units web ask files habits keys acts clips update typing shape spread themes own tabs windows dates zones words timers colors snips controls captures scripts work hots backup inputs grants english; do "$app" --check "$part" & jobs+=($!); done
failed=0
for job in "${jobs[@]}"; do wait "$job" || failed=1; done
# This one is timed, so it runs alone.
"$app" --check mac || failed=1
exit $failed
