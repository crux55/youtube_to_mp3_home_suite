#!/bin/bash
# Pull the latest code, update yt-dlp, check the NAS, then run one download pass.
# Used by the systemd service in deploy/. Settings (all optional) come from
# ~/.config/youtube-suite/env - see deploy/README.md.
set -u
cd "$(dirname "$0")"

ENV_FILE="${YOUTUBE_SUITE_ENV:-$HOME/.config/youtube-suite/env}"
# shellcheck disable=SC1090
[ -f "$ENV_FILE" ] && set -a && . "$ENV_FILE" && set +a

PY="${PYTHON:-python3}"
MEDIA_ROOT="${MEDIA_ROOT:-/mnt/UBERVAULT}"
MIN_FREE_GB="${MIN_FREE_GB:-50}"

notify() {  # notify "title" "body" [priority]
    [ -n "${NOTIFY_URL:-}" ] && [ -n "${NOTIFY_TOKEN:-}" ] || return 0
    "$PY" - "$1" "$2" "${3:-high}" <<'PYEOF' | curl -s -m 15 -o /dev/null -X POST "$NOTIFY_URL" \
        -H "Authorization: Bearer $NOTIFY_TOKEN" -H "Content-Type: application/json" --data @- \
        || echo "could not send notification" >&2
import json, sys
print(json.dumps({"title": sys.argv[1], "body": sys.argv[2], "priority": sys.argv[3]}))
PYEOF
}

# Touch the automount first so mountpoint sees it.
ls "$MEDIA_ROOT" >/dev/null 2>&1
if ! mountpoint -q "$MEDIA_ROOT"; then
    echo "$MEDIA_ROOT is not mounted; refusing to download onto the local disk" >&2
    notify "YouTube suite: NAS not mounted" "$MEDIA_ROOT is not mounted on $(hostname). Nothing was downloaded."
    exit 1
fi

free_gb=$(df -P -BG "$MEDIA_ROOT" | awk 'NR==2 {gsub("G","",$4); print $4}')
if [ "${free_gb:-0}" -lt "$MIN_FREE_GB" ]; then
    echo "Only ${free_gb} GB free on $MEDIA_ROOT (minimum ${MIN_FREE_GB} GB); skipping this run" >&2
    notify "YouTube suite: NAS nearly full" "Only ${free_gb} GB free on the NAS (limit ${MIN_FREE_GB} GB). Downloads paused until space is freed."
    exit 1
fi

git pull --ff-only || echo "git pull failed; continuing with current code" >&2

# YouTube changes often and an old yt-dlp quietly breaks, so update every run.
if ! "$PY" -m pip install --quiet --disable-pip-version-check --upgrade -r requirements.txt; then
    echo "yt-dlp update failed; continuing with the installed version" >&2
    notify "YouTube suite: yt-dlp update failed" "pip could not update yt-dlp on $(hostname); running with $("$PY" -m yt_dlp --version 2>/dev/null)." normal
fi
echo "yt-dlp $("$PY" -m yt_dlp --version 2>/dev/null), ${free_gb} GB free on NAS"

exec "$PY" main.py
