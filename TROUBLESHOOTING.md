# Troubleshooting and agent handoff

## Historical file map

Use [INVENTORY.md](INVENTORY.md) for the live observations. The file map below preserves the earlier setup notes and production paths.

| Area | Historical paths and behavior |
| --- | --- |
| Controller | `~/vtv-kiosk-local/server.py`, `static/index.html`, and `static/logo.png`. Handles target configuration, local recovery and Wi-Fi. Runtime state was in `~/vtv-kiosk-local/config.json`. |
| systemd | `/etc/systemd/system/vtv-kiosk-controller.service`. Check the loaded unit, service account, working directory and drop-ins. |
| Labwc | `~/.config/labwc/autostart` and `rc.xml`. System startup at `/etc/xdg/labwc/autostart`, with a reported `autostart.desktop-backup` alongside it. |
| Splash | `/usr/share/plymouth/themes/vtv-kiosk/{vtv-kiosk.plymouth,vtv-kiosk.script,logo.png}`, plus an original logo reportedly at `~/logo.png`. Theme selection and initramfs regeneration were reported. Check `/boot/firmware/cmdline.txt` and `config.txt`. The rainbow splash change was proposed. |
| Networking | NetworkManager profiles for Wi-Fi and Mac Direct Ethernet. Tailscale and Cloudflare Tunnel were reportedly installed, configured or tested. |
| Touch and browser | Squeekboard layouts under `/usr/share/misc/squeekboard/keyboards/` were investigated. Chromium reportedly used `~/.config/chromium-vtv/`. Let Chromium create a new profile on the replacement. |
| Experiments | `/etc/systemd/system/vtv-kiosk-ready.service`, `/usr/local/bin/vtv-kiosk-ready`, and `/etc/systemd/system/plymouth-quit.service.d/override.conf` were reportedly reverted. Confirm their presence and effective state. |

## Collect evidence for the symptom

- **One checkout URL fails and another works, or `curl` reports `certificate is not yet valid`.** Check `timedatectl` on the Pi. The Pi has no battery-backed clock, and the school network blocks NTP on UDP port 123, so `systemd-timesyncd` cannot sync. A clock that falls behind rejects newly issued certificates. On December 3, 2026, the clock read November 13, and the `vtv.dom.studio` certificate was valid from November 19. Confirm that `htpdate.service` is active and that `journalctl -u htpdate -b` shows no errors. Run `sudo /usr/sbin/htpdate -q -d https://www.google.com` to see the offset without changing the clock.
- **SSH fails before login.** Use the Pi's current LAN IP or check its active interface from the Pi console. Verify the SSH host key before establishing trust.
- **The controller does not start.** Use `systemctl status vtv-kiosk-controller.service`, `systemctl cat vtv-kiosk-controller.service` and `journalctl -u vtv-kiosk-controller.service -b` locally. Compare the service account, command and config with the captured files. Review logs and drop-ins for private values before sharing.
- **Chromium fails to open.** Check the active graphical session through `loginctl`, then confirm which Labwc autostart executes and inspect its Chromium command. Determine the loopback address and port from the reviewed controller and test that URL on the Pi.
- **The recovery UI opens but the checkout site fails.** Check the approved target, default route and DNS on the Pi. Compare active connection types and IP methods to the sanitized inventory. Keep private URLs, IPs and SSIDs out of shared logs.
- **Touch or on-screen keyboard behaves differently.** Compare Labwc input configuration and Squeekboard package/version and startup. Check for modified packaged keyboard layouts and user overrides.
- **The splash is missing or hangs.** Check the selected theme, installed assets, effective boot flags, initramfs and Plymouth services. Check for the historical readiness experiment before changing anything.

Record the capture date, observed paths, verified dependencies, OS release, and the smoke-test result on a replacement device. Keep observations distinct from the historical file map. Save evidence that has been reviewed for sensitive information.
