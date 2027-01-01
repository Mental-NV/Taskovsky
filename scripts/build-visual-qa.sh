#!/bin/zsh
set -euo pipefail
umask 077
cd "${0:A:h:h}"
source_dir="$PWD/Tools/TaskovskyVisualQA"
case "${1:-}" in
    "") parent="$PWD/build/visual-qa" ;;
    --install) parent="$HOME/Applications" ;;
    *) print -u2 "Usage: $0 [--install]"; exit 2 ;;
esac
name="Taskovsky Visual QA.app"
app="$parent/$name"
if [[ -e "$app" || -L "$app" ]]; then
    if [[ -n "${1:-}" ]]; then
        print -u2 "Already installed. Keep this build for permission continuity. Move it aside before an intentional update."
        exit 1
    fi
    # Keep older diagnostic builds available. Never replace the installed app.
    parent="$(mktemp -d "$parent/build.XXXXXXXX")"
    app="$parent/$name"
fi
mkdir -p "$parent"
swift build --package-path "$source_dir" --disable-sandbox -c release -j 6 -debug-info-format none
bin="$(swift build --package-path "$source_dir" -c release --show-bin-path)"
stage="$(mktemp -d "$parent/.visual-qa.XXXXXXXX")"
bundle="$stage/$name"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$source_dir/Info.plist" "$bundle/Contents/Info.plist"
cp "$bin/TaskovskyVisualQA" "$bundle/Contents/MacOS/"
plutil -lint "$bundle/Contents/Info.plist"
swift "$source_dir/make-icon.swift" "$bundle/Contents/Resources/AppIcon.icns"
codesign --sign "${VISUAL_QA_SIGN_IDENTITY:--}" --options runtime --timestamp=none "$bundle"
codesign --verify --deep --strict "$bundle"
[[ ! -e "$app" && ! -L "$app" ]]
mv -n "$bundle" "$app"
rmdir "$stage"
codesign --verify --deep --strict "$app"
print -r -- "$app"
