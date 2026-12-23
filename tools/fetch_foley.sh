#!/usr/bin/env bash
# Downloads the CC0 source recordings used by tools/build_foley.py, from BigSoundBank.com
# (Joseph Sardin's library; every sound there is CC0 1.0, see https://bigsoundbank.com/licenses.html).
# Usage: tools/fetch_foley.sh <download folder>
set -euo pipefail
DEST="${1:?usage: fetch_foley.sh <download folder>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$DEST" && cd "$DEST"
# The list of recordings is whatever build_foley.py asks for.
for n in $(python3 "$HERE/build_foley.py" --list); do
	[ -s "$n.ogg" ] && continue
	curl -fsSL -o "$n.ogg" "https://bigsoundbank.com/UPLOAD/ogg/$n.ogg"
	echo "got $n.ogg"
	sleep 0.2
done
