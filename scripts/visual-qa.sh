#!/bin/zsh
# Start a fresh process through Launch Services so the app owns its access.
set -euo pipefail
umask 077
app="$HOME/Applications/Taskovsky Visual QA.app"
if [[ ! -d "$app" ]]; then
    print -u2 "Run scripts/build-visual-qa.sh --install first."
    exit 2
fi
codesign --verify --deep --strict -R='identifier "local.taskovsky.visualqa"' "$app"
output="$(mktemp "${TMPDIR:-/tmp}/taskovsky-qa.XXXXXXXX")"
trap '/bin/rm "$output"' EXIT
/usr/bin/open -g -n -W --stdout "$output" "$app" --args --qa "$@"
python3 -B - "$output" <<'PY'
import json
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_text()
if not raw:
    sys.exit("The utility returned no result. Check the installed app.")
print(raw, end="")
sys.exit(0 if json.loads(raw)["ok"] else 1)
PY
