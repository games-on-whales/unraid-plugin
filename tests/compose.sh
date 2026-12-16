#!/bin/bash
# Exercise the installer and the generated boot script without a Docker daemon.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 - "$tmp" <<'PY'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse('gow.plg')
check = next(x.text for x in root.findall('FILE/INLINE') if 'compose.manager.plg' in x.text)
Path(sys.argv[1], 'check').write_text(check.replace('/boot/config/plugins', sys.argv[1]))
assert ET.parse('unraid-ca/gow.xml').find('.//RequiresFile') is None
PY

docker() {
    case "$*" in
        info) return 0 ;;
        "compose version") test -f "$tmp/ready" ;;
        "compose -f $tmp/stack up -d") echo start >> "$tmp/calls" ;;
        *) return 1 ;;
    esac
}
if (source "$tmp/check") >/dev/null; then
    echo "Installer accepted a missing provider" >&2
    exit 1
fi
for provider in compose.manager.plg unraid-docker-folders-modern.plg ready; do
    touch "$tmp/$provider"
    (source "$tmp/check")
    rm "$tmp/$provider"
done

source <(sed -n '/^install_autostart() {/,/^}/p' scripts/deploy.sh)
info() { :; }
GO_SCRIPT=$tmp/go
COMPOSE_FILE=$tmp/stack
RENDER_NODE=''
GPU_VENDOR=''
touch "$COMPOSE_FILE"
install_autostart
sed -i "s|/tmp/gow-autostart.log|$tmp/log|;s/^) &$/)/" "$GO_SCRIPT"
sleep() {
    if [[ $i == 3 && $mode == delayed ]]; then touch "$tmp/ready"; fi
}
mode=missing
source "$GO_SCRIPT"
grep -q 'timed out.*Docker Compose' "$tmp/log"
test ! -e "$tmp/calls"
mode=delayed
source "$GO_SCRIPT"
test "$(cat "$tmp/calls")" = start
echo "Compose installer and autostart checks passed"
