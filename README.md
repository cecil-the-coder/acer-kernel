# Linux kernel for the Acer Aspire 16 AI (A16-11MT, Snapdragon X, x1p42100)

[Omarchy's](https://github.com/omacom/omarchy-pkgs) `linux-omarchy-aarch64` 7.3.6-29, built with Nix and
cross-compiled from x86_64, plus these patches in `kernel/patches/`:

| Patch | What it does |
|---|---|
| 0001 | Full 24-bit colour on the built-in display from the first modeset |
| 0002 | The lid switch no longer wakes the laptop by itself |
| 0003 | Embedded controller: fan control, fan speed, sleep flags. Needs a device tree overlay (not here yet) |
| 0004 | Webcam (OV05C10), from Linux 7.4. Needs a device tree overlay (not here yet) |
| 0005 | Faster Wi-Fi reconnect after sleep, from Omarchy 7.3.6-35 |

**Experimental:** tested on one laptop. Use at your own risk.

`nix build .#kernel-lean` builds a small kernel for testing, `nix build .#kernel` the full one. The `kernel`
workflow does the same on GitHub and attaches the result to a release. Import it on the laptop with
`zstd -dc kernel-lean.closure.zst | sudo nix-store --import`.

**Resets during sleep:** boot with `qcom_aoss.prevent_aoss_sleep=1`. Without it, this laptop resets if it is in
its deepest sleep state at a full hour since boot (see [x1e-sleep](https://github.com/justririll/x1e-sleep)).
The workaround is still being tested here.

No Acer or Qualcomm firmware is included. License: GPL-2.0-only, like the kernel; the source of every build
is kernel.org's tarball, the pinned Omarchy patches and this repository.
