#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

REPO="gioahumada/agent-notify"
APP="Agent Notify"
PROJECT="App/AgentNotify.xcodeproj/project.pbxproj"
OUT="build/release"

usage() {
  cat <<EOF
usage: scripts/release.sh <command>
  key              create the update signing key (once) and print its public half
  prep <version>   set the version and check CHANGELOG.md has a section for it
  package          build the app and make the zip, disk image and signed latest.json
  publish          package, then create the GitHub release v<version> with them
EOF
  exit 1
}

version() { sed -n 's/.*MARKETING_VERSION = \([^;]*\);.*/\1/p' "$PROJECT" | head -1; }

notes() {
  awk -v v="$1" '
    $0 ~ "^## \\[?" v "\\]?" { on = 1; next }
    on && /^## / { exit }
    on { print }
  ' CHANGELOG.md | sed -e '/./,$!d'
}

prep() {
  new="$1"
  echo "$new" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "error: $new is not x.y.z" >&2; exit 1; }
  [ -n "$(notes "$new")" ] || { echo "error: CHANGELOG.md has no notes under \"## $new\"" >&2; exit 1; }
  build=$(sed -n 's/.*CURRENT_PROJECT_VERSION = \([0-9]*\);.*/\1/p' "$PROJECT" | head -1)
  sed -i '' -e "s/MARKETING_VERSION = [^;]*;/MARKETING_VERSION = $new;/" \
    -e "s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = $((build + 1));/" "$PROJECT"
  echo "Version $new (build $((build + 1))). Commit it as \"chore(release): $new\", then run scripts/release.sh publish."
}

dmg() {
  app="$1"; image="$2"
  staging="$OUT/dmg"; rw="$OUT/rw.dmg"
  rm -rf "$staging" "$rw" "$image"
  mkdir -p "$staging/.background"
  ditto "$app" "$staging/$APP.app"
  ln -s /Applications "$staging/Applications"
  if command -v rsvg-convert >/dev/null; then
    rsvg-convert -w 640 -h 400 App/Brand/dmg/background.svg -o "$staging/.background/background.png"
  fi
  hdiutil create -quiet -volname "$APP" -srcfolder "$staging" -fs HFS+ -format UDRW -ov "$rw"
  mount=$(hdiutil attach -readwrite -noverify -noautoopen "$rw" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -1)
  osascript >/dev/null 2>&1 <<EOF || echo "note: Finder could not lay out the disk image window"
tell application "Finder"
  tell disk (do shell script "basename " & quoted form of "$mount")
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 520}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    try
      set background picture of opts to file ".background:background.png"
    end try
    set position of item "$APP.app" of container window to {170, 190}
    set position of item "Applications" of container window to {470, 190}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
  sync
  hdiutil detach -quiet "$mount"
  hdiutil convert -quiet "$rw" -format UDZO -imagekey zlib-level=9 -o "$image"
  rm -rf "$rw" "$staging"
}

package() {
  v=$(version)
  [ -n "$(notes "$v")" ] || { echo "error: CHANGELOG.md has no notes under \"## $v\"" >&2; exit 1; }
  scripts/build.sh >/dev/null
  rm -rf "$OUT"; mkdir -p "$OUT"
  ditto -c -k --keepParent "build/$APP.app" "$OUT/Agent-Notify.zip"
  dmg "build/$APP.app" "$OUT/Agent-Notify-$v.dmg"
  notes "$v" > "$OUT/notes.md"
  swift scripts/sign-release.swift sign "$OUT/Agent-Notify.zip" "$v" \
    "https://github.com/$REPO/releases/download/v$v/Agent-Notify.zip" "$OUT/notes.md" "$OUT/latest.json"
  echo "$OUT: Agent-Notify-$v.dmg, Agent-Notify.zip, latest.json"
}

publish() {
  [ -z "$(git status --porcelain)" ] || { echo "error: commit your changes first" >&2; exit 1; }
  package
  v=$(version)
  gh release create "v$v" --repo "$REPO" --target "$(git rev-parse HEAD)" --title "$APP $v" \
    --notes-file "$OUT/notes.md" "$OUT/Agent-Notify-$v.dmg" "$OUT/Agent-Notify.zip" "$OUT/latest.json"
}

case "${1:-}" in
  key) swift scripts/sign-release.swift key ;;
  prep) [ $# -eq 2 ] || usage; prep "$2" ;;
  package) package ;;
  publish) publish ;;
  *) usage ;;
esac
