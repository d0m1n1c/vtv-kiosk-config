# Working on the VTV Raspberry Pi kiosk

Start with [README.md](README.md) for setup, [INVENTORY.md](INVENTORY.md) for observed packages and production paths, and [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for symptom-specific diagnostics. The [Equipment Checkout app](https://gitlab.com/z3cka/equipment_checkout) lives separately. Use it for checkout UI, API, or database behavior.

## Diagnose by startup stage

1. **Boot and splash** — Check Plymouth theme selection, kernel splash flags and the destination initramfs. Compare `payload/plymouth/` and the observed boot flags in the inventory.
2. **Graphical session** — Check LightDM autologin and the `rpd-labwc` session. Compare user and system Labwc files with `payload/labwc/`. Check touchscreen, Chromium and Squeekboard startup in the active session.
3. **Local controller** — Check `vtv-kiosk-controller.service` and its current boot journal. Test `http://127.0.0.1:8765/` from the Pi. Compare the effective unit to `payload/systemd/`; the live capture and replacement installer use different paths. Controller source and recovery UI are under `payload/controller/`.
4. **Checkout target** — If the local screen loads, check the configured target, active NetworkManager connection, DNS and routing from the Pi. Escalate app errors with the time and sanitized symptom so they can be matched against app logs.

## Evidence and verification

- Begin production troubleshooting with read-only checks. Collect the symptom, last working state, recent changes, device and OS, and the relevant sanitized service or session output. Obtain device access from the operator when live evidence is needed.
- Use `scripts/capture.sh` for a fresh snapshot. Its ignored `capture/` output stays local until reviewed. Keep credentials, browser state, student data and runtime target history out of commits and shared diagnostics. Preserve destination storage identifiers when editing boot flags.
- Validate script syntax, Python import and Labwc XML after edits. For deployment changes, use a replacement Pi to verify boot, touch and keyboard, the controller and checkout connectivity, including recovery after a reboot.
- The repo records a December 2026 snapshot. The full replacement boot and the historical Squeekboard patch are still unverified. Record any new observations with the device and date.
