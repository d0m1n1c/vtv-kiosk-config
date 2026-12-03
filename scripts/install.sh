#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
payload=$repo/payload
if [[ $# != 2 ]]; then
    echo "Usage: $0 KIOSK_USER /path/to/local-config.json" >&2
    exit 2
fi
user=$1
config=$2
required=(
    controller/server.py controller/static/index.html controller/static/logo.png
    labwc/autostart labwc/rc.xml labwc/environment systemd/vtv-kiosk-controller.service
)
for file in "${required[@]}"; do
    if [[ ! -f "$payload/$file" || -L "$payload/$file" || ! -s "$payload/$file" ]]; then
        printf 'Missing reviewed payload file: %s\n' "$file" >&2
        exit 1
    fi
done
if [[ $EUID != 0 ]]; then
    echo 'Run with sudo on the destination Pi.' >&2
    exit 1
fi
if [[ $(uname -s) != Linux || ! -d /run/systemd/system ]]; then
    echo 'The destination needs a running Linux systemd installation.' >&2
    exit 1
fi
if [[ ! "$user" =~ ^[a-z_][a-z0-9_-]*$ || "$user" == root ]]; then
    echo 'Supply a non-root kiosk username.' >&2
    exit 1
fi
home_dir=$(getent passwd "$user" | cut -d: -f6)
if [[ "$home_dir" != /home/* || ! -d "$home_dir" ]]; then
    echo 'Create the kiosk account and its home directory first.' >&2
    exit 1
fi
unit=vtv-kiosk-controller.service
python3 - "$config" "$payload/controller/server.py" <<'PYTHON'
import ast
import json
import pathlib
import sys
from urllib.parse import urlsplit

config, server = sys.argv[1:]
data = json.loads(pathlib.Path(config).read_text())
if not isinstance(data, dict) or not isinstance(data.get("targetUrl"), str):
    sys.exit("Set targetUrl in a private controller config.")
target = urlsplit(data["targetUrl"])
if (target.scheme not in {"http", "https"} or not target.hostname
        or target.hostname.endswith(".invalid") or target.username is not None):
    sys.exit("Set an approved HTTP(S) target without embedded credentials.")
if data.get("recentTargets", []) != []:
    sys.exit("Start the replacement with an empty recentTargets list.")
ast.parse(pathlib.Path(server).read_text(), filename=server)
PYTHON
bash -n "$payload/labwc/autostart"
python3 -c 'import sys, xml.etree.ElementTree as ET; ET.parse(sys.argv[1])' "$payload/labwc/rc.xml"

controller=/opt/vtv-kiosk
state=/var/lib/vtv-kiosk
labwc=$home_dir/.config/labwc
sources=(
    "$payload/controller/server.py" "$payload/controller/static/index.html"
    "$payload/controller/static/logo.png" "$config" "$payload/systemd/$unit"
    "$payload/labwc/autostart" "$payload/labwc/rc.xml" "$payload/labwc/environment"
)
destinations=(
    "$controller/server.py" "$controller/static/index.html" "$controller/static/logo.png"
    "$state/config.json" "/etc/systemd/system/$unit"
    "$labwc/autostart" "$labwc/rc.xml" "$labwc/environment"
)
for directory in /opt "$controller" "$controller/static" "$state" "$home_dir" "$home_dir/.config" "$labwc"; do
    if [[ -L "$directory" || ( -e "$directory" && ! -d "$directory" ) ]]; then
        printf 'Unexpected destination directory: %s\n' "$directory" >&2
        exit 1
    fi
done
for index in "${!sources[@]}"; do
    destination=${destinations[$index]}
    if [[ -L "$destination" || ( -e "$destination" && ! -f "$destination" ) ]] ||
        { [[ -f "$destination" ]] && ! cmp -s "${sources[$index]}" "$destination"; }; then
        printf 'Existing destination requires manual review: %s\n' "$destination" >&2
        exit 1
    fi
done
install -d -o root -g root -m 0755 "$controller" "$controller/static"
install -d -o root -g root -m 0700 "$state"
runuser -u "$user" -- mkdir -p "$labwc"
modes=(0644 0644 0644 0600 0644 0755 0644 0644)
for index in "${!sources[@]}"; do
    destination=${destinations[$index]}
    mode=${modes[$index]}
    if [[ "$destination" == "$labwc/"* ]]; then
        runuser -u "$user" -- bash -c 'umask 077; cat > "$1" && chmod "$2" "$1"' \
            _ "$destination" "$mode" < "${sources[$index]}"
    else
        install -o root -g root -m "$mode" "${sources[$index]}" "$destination"
    fi
done
systemd-analyze verify "/etc/systemd/system/$unit"
systemctl daemon-reload
systemctl enable --now "$unit"
