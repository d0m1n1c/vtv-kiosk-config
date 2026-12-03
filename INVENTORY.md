# Live Pi inventory

Read-only SSH capture on December 3, 2026. Debian 13 (trixie), arm64, Raspberry Pi kernel `6.18.39+rpt-rpi-v8`.

| Area | Observed |
| --- | --- |
| Controller | `/home/dom/vtv-kiosk-local/server.py`, `static/index.html`, `static/logo.png`, and a runtime `config.json` were present. `vtv-kiosk-controller.service` was enabled and active with no drop-ins. It runs as root and binds to `127.0.0.1:8765`. The runtime config stayed on the Pi. |
| Labwc | User `autostart`, `rc.xml` and `environment` were present. Package verification detected changes in `/etc/xdg/labwc/autostart`, `/etc/xdg/labwc/rc.xml` and `/etc/xdg/labwc-greeter/environment`. All six files are represented in the payload. The system autostart starts Kanshi. |
| Login | LightDM was active and enabled. Its config selected `rpd-labwc` and autologin for the kiosk account. A tty1 autologin drop-in was present. Its effective behavior remains unverified. |
| Splash | Plymouth config selected `vtv-kiosk`. Its definition, script and PNG were present, as were two firmware initramfs images. Firmware had `auto_initramfs=1` and `disable_splash=1` under the final `[all]` section for the latter. The observed kernel splash arguments were `quiet splash plymouth.ignore-serial-consoles loglevel=0 vt.global_cursor_default=0 logo.nologo`. Preserve the destination's storage and root arguments. Initramfs contents remain unverified. |
| Networking | NetworkManager was enabled and active. The active Wi-Fi connection used IPv4 and IPv6 auto. Active Ethernet used manual IPv4 and link-local IPv6. Set the direct Ethernet address and prefix for the destination locally. Connection names, addresses and secrets stayed on the Pi. |
| Overlay networking | Tailscale was enabled and active. The `cloudflared` service was absent and the package query did not show an installed Cloudflare Tunnel package. Tunnel setup elsewhere remains unverified. |
| Time sync | Added December 3, 2026. `systemd-timesyncd` was active but never synchronized, because NTP requests to the Debian pool timed out on the school network. The clock was about 20 days behind, so the `vtv.dom.studio` certificate was rejected as not yet valid. The Pi last booted on November 20 at about noon, the day after Cloudflare issued that certificate, and started with its clock near October 31. The journal is not persistent, so earlier boots were not recorded. `htpdate` now sets the time from HTTPS `Date` headers. Its config is in `payload/htpdate/htpdate.default`, and `timesyncd` was left enabled. |
| Readiness experiment | The readiness unit was not loaded. The expected service file, helper and Plymouth override did not appear at the historical paths. |

## Observed package versions

| Package | Version |
| --- | --- |
| chromium | `1:150.0.7871.181-1~deb13u1+rpt1` |
| labwc | `0.9.8-1+rpt1` |
| rpd-wayland-core | `1.18` |
| lightdm | `1.32.0-6+rpt2` |
| kanshi | `1.5.1-2+b1` |
| squeekboard | `1.43.1-1+rpt1`, held |
| wtype | `0.4-3+b1` |
| wvkbd | `0.15-1` |
| unclutter | `8-25+nmu1` |
| plymouth, plymouth-themes | `24.004.60-5` |
| initramfs-tools | `0.148.4+rpt2` |
| network-manager | `1.52.1-1+rpt4` |
| tailscale | `1.102.3` |
| htpdate | `1.3.7-2+b3`, installed December 3, 2026 |
| gir1.2-gtk-4.0 | `4.18.6+ds-2` |

The autostart comment refers to a patched Squeekboard. The binary resolved to `/usr/bin/squeekboard`, the installed version matched the Raspberry Pi package candidate and `dpkg -V squeekboard` reported no tracked mismatches. The patch source and any custom build steps remain unverified. Validate keyboard behavior on the replacement.

## Payload differences

The controller's built-in private checkout address became an example domain. Installer paths move controller code and state to root-owned directories. The service sets a private file creation mask and Chromium's profile path uses the kiosk user's home directory. Both PNG copies had embedded metadata removed. The production files were left untouched. Backup files, editor swap files, live browser state and runtime config are excluded.
