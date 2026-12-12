#!/bin/sh
# Assemble a project folder that FridaCodeManager (or Nyxian) can import.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/dist/Otracker-fcm.zip}"
case "$OUT" in
  /*) ;;
  *) OUT="$PWD/$OUT" ;;
esac
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

PROJECT="$STAGE/Otracker"
mkdir -p "$PROJECT/Resources"

cp "$ROOT"/Otracker/*.swift "$PROJECT"/
cp "$ROOT/packaging/fcm/Info.plist" "$PROJECT/Resources/Info.plist"
cp "$ROOT/packaging/fcm/DontTouchMe.plist" "$PROJECT/Resources/DontTouchMe.plist"
cp "$ROOT/packaging/entitlements.plist" "$PROJECT/entitlements.plist"
cp "$ROOT/docs/icon.png" "$PROJECT/Resources/AppIcon.png"

mkdir -p "$(dirname "$OUT")"
( cd "$STAGE" && zip -qry "$OUT" Otracker )
echo "wrote $OUT"
