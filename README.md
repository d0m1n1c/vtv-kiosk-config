# VTV Raspberry Pi kiosk

Raspberry Pi configuration for the VTV Equipment Checkout kiosk. Labwc starts Chromium, which opens a local controller. The controller loads the configured checkout site and provides a recovery screen for network and target settings. The payload includes a Plymouth boot theme.

The configuration was captured from a running arm64 Pi on December 3, 2026. See the [device inventory](INVENTORY.md) for package versions and the [troubleshooting guide](TROUBLESHOOTING.md) for diagnostics. For agent-assisted troubleshooting, start with [AGENTS.md](AGENTS.md). The controller UI passed a local smoke test. A full installation and reboot on a replacement Pi still need validation.

## Recreate on a replacement Pi

Clone this repository on the replacement Pi before running the installer.

```bash
git clone https://github.com/d0m1n1c/vtv-kiosk-config.git
cd vtv-kiosk-config
```

1. Start with the captured arm64 Raspberry Pi desktop environment based on Debian 13. Use the package and session details in [INVENTORY.md](INVENTORY.md). Create the kiosk account and configure LightDM for the `rpd-labwc` session with that account as the autologin user.
2. Review the bundled payload and verify that the destination has the expected `wlan0` and `eth0` interfaces. Chromium opens the loopback controller on port 8765. The systemd service uses root for NetworkManager operations. The replacement places its code in root-owned `/opt/vtv-kiosk` and its private runtime state in `/var/lib/vtv-kiosk`. The kiosk account owns its Labwc files.
3. Copy `config/config.example.json` to `config.local.json` and replace `targetUrl` with an approved checkout URL. Leave `recentTargets` empty.
4. On the destination Pi, run `sudo ./scripts/install.sh KIOSK_USER ./config.local.json`. The installer stages the controller and user Labwc files, then enables and starts the reviewed systemd unit. It stops on different existing destination files. A restarted Labwc session or a reboot is needed to test kiosk autostart.
5. Apply confirmed system-wide Labwc changes if needed. Compare the destination defaults with `payload/labwc/system-autostart`, `system-rc.xml` and `greeter-environment` before applying them to the corresponding paths in the inventory. Keep its original available for recovery.
6. Restore Plymouth separately. Place the reviewed theme in `/usr/share/plymouth/themes/vtv-kiosk/` and confirm the definition points to the installed script and assets. Activate it and regenerate initramfs using the destination release's documented Plymouth tooling. Add only verified splash flags to the existing single-line boot command line and preserve all root and storage arguments. Apply any confirmed firmware directive within the appropriate existing section. Keep boot-file backups on the destination Pi.
7. Configure new Wi-Fi credentials and any direct Ethernet settings locally. For Mac Direct Ethernet, confirm the interface, addressing mode, subnet and whether a default route is intended. Provision Tailscale or Cloudflare Tunnel separately if the capture confirms they are needed. Install `htpdate` and copy `payload/htpdate/htpdate.default` to `/etc/default/htpdate`, because the school network blocks NTP. Confirm `timedatectl` shows the correct time. Enroll the replacement as a new device. Verify boot, touch, Chromium launch, checkout connectivity and the local recovery screen after a reboot.

## Capture the working Pi

Use the Pi's LAN IP if multicast DNS fails. Establish SSH trust using the Pi's verified host key. For password login, keep an authenticated SSH multiplexing session open and pass its socket as `VTV_SSH_CONTROL_PATH`. Then run:

```bash
./scripts/capture.sh KIOSK_USER@KIOSK_HOST
```

The script uses read-only SSH and writes into an ignored, private local directory under `capture/`. It records platform, package versions, service state, known paths, selected boot flags and active NetworkManager connection types and IP methods. It pulls an explicit list of controller, Labwc, systemd and Plymouth candidates. Keep passwords, tunnel credentials, saved connection files, browser profiles, raw boot files and live controller config on the device. Candidate source can still contain embedded private values. Review text and image metadata locally before promoting any file to `payload/` or sharing inventory.

The list of additional paths helps find modifications outside the original file map. Review systemd drop-ins, display-manager autologin, user session startup, polkit permissions, touch input and keyboard changes on the Pi. Package ownership alone cannot establish that a file was edited. Document each confirmed dependency and local customization before declaring the capture complete. See [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
