#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT_DIR/scripts/build-app.sh"

SRC_APP="$ROOT_DIR/dist/Janus.app"
DEST_APP="/Applications/Janus.app"

if pgrep -x "Janus" >/dev/null 2>&1; then
  echo "==> Stopping running Janus instance..."
  pkill -x "Janus" || true
  sleep 0.5
fi

echo "==> Installing to $DEST_APP..."
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  echo "==> Registering with LaunchServices..."
  "$LSREGISTER" -f "$DEST_APP"
fi

echo "==> Launching Janus..."
open "$DEST_APP"
echo "==> Installed! Click the Janus arch icon in your menu bar to set it as your default browser."
