#!/usr/bin/env bash
# Copy this checkout into the installed Omarchy plugin and reload the shell.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
manifest="$root/manifest.json"

if [[ ! -f "$manifest" ]]; then
  echo "No manifest.json in $root" >&2
  exit 1
fi

id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$manifest")
dest="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/$id"

if [[ "$root" -ef "$dest" ]]; then
  echo "Run this script from the plugin checkout, not from the installed copy." >&2
  exit 1
fi

mkdir -p "$dest"
rsync -a --delete \
  --exclude .git/ \
  --exclude __pycache__/ \
  --exclude '*.pyc' \
  "$root/" "$dest/"

omarchy plugin validate "$dest"
omarchy restart shell

for _ in $(seq 1 40); do
  if omarchy-shell "$id" close >/dev/null 2>&1; then
    echo "Updated $id in $dest"
    exit 0
  fi
  sleep 0.25
done

echo "Copied $id to $dest, but the shell did not answer IPC yet." >&2
exit 1
