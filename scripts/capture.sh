#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
host=${1:-dom@vtv-kiosk.local}
if [[ $# -gt 1 || "$host" == -* ]]; then
    echo "Usage: $0 [user@hostname-or-IP]" >&2
    exit 2
fi
remote=(ssh -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=yes)
if [[ -n ${VTV_SSH_CONTROL_PATH:-} ]]; then
    remote+=(-S "$VTV_SSH_CONTROL_PATH")
fi
remote+=("$host")
"${remote[@]}" true

umask 077
mkdir -p "$repo/capture"
output=$(mktemp -d "$repo/capture/session.XXXXXXXX")
printf 'Private capture directory: %s\n' "$output"
"${remote[@]}" 'bash -s' > "$output/inventory.txt" <<'REMOTE'
set -eu
echo '## Platform'
awk -F= '$1 ~ /^(ID|VERSION_ID|VERSION_CODENAME|PRETTY_NAME)$/' /etc/os-release
uname -rm

echo '## Relevant installed packages'
dpkg-query -W -f='${db:Status-Abbrev}\t${binary:Package}\t${Version}\n' |
    awk '$1 ~ /^[ih]i$/ && $2 ~ /^(chromium|labwc|plymouth|squeekboard|wvkbd|wtype|unclutter|gir1.2-gtk-4.0|network-manager|tailscale|cloudflared|lightdm|raspberrypi-ui-mods|rpd-wayland-core|kanshi|initramfs-tools)/'

echo '## Relevant service state'
for unit in vtv-kiosk-controller vtv-kiosk-ready plymouth-start plymouth-quit plymouth-quit-wait NetworkManager tailscaled cloudflared lightdm display-manager; do
    printf '%s ' "$unit"
    systemctl show "$unit.service" -p LoadState -p ActiveState -p UnitFileState --value |
        paste -sd ' ' -
done

echo '## Known paths and package ownership'
for path in \
    "$HOME/vtv-kiosk-local/server.py" "$HOME/vtv-kiosk-local/config.json" \
    "$HOME/vtv-kiosk-local/static/index.html" "$HOME/vtv-kiosk-local/static/logo.png" \
    "$HOME/.config/labwc/autostart" "$HOME/.config/labwc/rc.xml" "$HOME/logo.png" \
    /etc/xdg/labwc/autostart /etc/xdg/labwc/autostart.desktop-backup \
    /etc/systemd/system/vtv-kiosk-controller.service /etc/systemd/system/vtv-kiosk-ready.service \
    /usr/local/bin/vtv-kiosk-ready /etc/systemd/system/plymouth-quit.service.d/override.conf \
    /etc/plymouth/plymouthd.conf /boot/firmware/config.txt /boot/firmware/cmdline.txt \
    /usr/share/plymouth/themes/vtv-kiosk/{vtv-kiosk.plymouth,vtv-kiosk.script,logo.png} \
    /usr/share/misc/squeekboard/keyboards "$HOME/.config/chromium-vtv"; do
    if [[ -e "$path" || -L "$path" ]]; then
        stat -c '%A %n' -- "$path"
        dpkg-query -S -- "$path" 2>/dev/null || true
    else
        printf 'missing or inaccessible %s\n' "$path"
    fi
done

echo '## Additional configuration file names for review'
for dir in "$HOME/vtv-kiosk-local" "$HOME/.config/labwc" /etc/xdg/labwc /etc/systemd/system /etc/NetworkManager/conf.d /etc/NetworkManager/dispatcher.d /etc/udev/rules.d /etc/polkit-1/rules.d /etc/xdg/autostart /etc/lightdm /usr/local/bin /usr/share/plymouth/themes/vtv-kiosk; do
    if [[ -d "$dir" ]]; then
        find "$dir" -maxdepth 2 \( -type f -o -type l \) -printf '%p\n' 2>/dev/null || true
    fi
done

echo '## Boot arguments relevant to splash'
if [[ -r /boot/firmware/cmdline.txt ]]; then
    tr ' ' '\n' < /boot/firmware/cmdline.txt |
        awk '/^(quiet|splash|logo.nologo|vt.global_cursor_default=[01]|plymouth.ignore-serial-consoles|loglevel=[0-9]+)$/'
fi
echo '## Firmware section headers and selected splash directives'
if [[ -r /boot/firmware/config.txt ]]; then
    awk '/^\[[[:alnum:]_-]+\]$/ || /^(disable_splash|auto_initramfs)=[01]$/' /boot/firmware/config.txt
fi

echo '## Active NetworkManager connection types (type and IP methods only)'
if command -v nmcli >/dev/null; then
    nmcli -g UUID connection show --active | while IFS= read -r uuid; do
        nmcli -g connection.type,ipv4.method,ipv6.method connection show uuid "$uuid"
    done
fi
REMOTE

# Candidates can contain hardcoded private values. Review before copying into payload.
# Only explicit paths are read. Do not follow links into other files.
while IFS='|' read -r local_path remote_path; do
    if "${remote[@]}" "test -f $remote_path && test ! -L $remote_path && test -r $remote_path" </dev/null; then
        mkdir -p "$output/$(dirname "$local_path")"
        "${remote[@]}" "test -f $remote_path && test ! -L $remote_path && cat -- $remote_path" </dev/null > "$output/$local_path"
    else
        printf 'Candidate unavailable: %s\n' "$remote_path" >&2
    fi
done <<'PATHS'
controller/server.py|"$HOME/vtv-kiosk-local/server.py"
controller/static/index.html|"$HOME/vtv-kiosk-local/static/index.html"
controller/static/logo.png|"$HOME/vtv-kiosk-local/static/logo.png"
labwc/autostart|"$HOME/.config/labwc/autostart"
labwc/rc.xml|"$HOME/.config/labwc/rc.xml"
labwc/environment|"$HOME/.config/labwc/environment"
labwc/system-autostart|/etc/xdg/labwc/autostart
labwc/system-rc.xml|/etc/xdg/labwc/rc.xml
labwc/greeter-environment|/etc/xdg/labwc-greeter/environment
systemd/vtv-kiosk-controller.service|/etc/systemd/system/vtv-kiosk-controller.service
plymouth/vtv-kiosk.plymouth|/usr/share/plymouth/themes/vtv-kiosk/vtv-kiosk.plymouth
plymouth/vtv-kiosk.script|/usr/share/plymouth/themes/vtv-kiosk/vtv-kiosk.script
plymouth/logo.png|/usr/share/plymouth/themes/vtv-kiosk/logo.png
PATHS
