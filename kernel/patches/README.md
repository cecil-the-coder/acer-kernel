# The 28 patches on top of Omarchy's kernel

`pkgs/kernel.nix` applies Omarchy's 680 in PKGBUILD order (`kernel/patch-order-29.txt`, snapshotted
from `recipes.kernel` = `pkgs/omarchy-recipes.nix`) and then ours, in filename order — `attrNames`
is sorted, so the zero padding is what keeps 0002 before 0010. Everything goes through
`patch -Np1 --fuzz=0`: no fuzz, so a patch that no longer applies fails the build instead of
landing crooked. Rebase procedure: `kernel/REBASE.md`.

Conventions: author and committer Cecil <cecilthecoder@proton.me>, no AI attribution (owner's rule);
vendor patches keep their own author and commit id. Local patches carry a `From:`/`Date:`/`Subject:`
header so they are `git am`-able and the public `acer-kernel` history says who wrote them.

Status legend: **local** = written here, no upstream copy; **carried** = another tree's patch kept
locally until the base carries it; **in flight** = posted upstream, not in 7.3.6.

## Local, generic — upstream candidates

| # | Files | Status | Notes |
|---|---|---|---|
| 0001 | `drivers/gpu/drm/msm/dp/dp_display.c` | local | bpp chosen before the DPCD read → 18 bpp fallback. Generic fix; worth sending. |
| 0002 | `drivers/input/keyboard/gpio_keys.c` | local | arm the wake-up by level, re-arm the edge on resume. Generic. |
| 0005 | `drivers/net/wireless/ath/ath12k/wmi.c` | carried | author Uriah Welcome (Omarchy); not among the 680, so keep until the base takes it. |
| 0007 | `drivers/acpi/platform_profile.c` | local | legacy `/sys/firmware/acpi` file on DT systems (ppd reads only the ACPI path). Alternative: let the EC driver expose the profiles — see `kernel/REBASE.md`. |

## Local, board drivers

| # | Files | Status | Notes |
|---|---|---|---|
| 0003 | `drivers/platform/arm64/acer-aspire-ai-ec.c` + Kconfig/Makefile | local | 617 lines. EC on I2C 0x70; RAM 0xB0/0xB1 (temp), 0xA6 (sleep), 0xA3 bit 6 (keyboard ready), 0x31/0x06 (kbd light); mailbox 0xB3 read, **0xB6 never written**. Config assert `EC_ACER_ASPIRE_AI=m` — without it the fan stays off. |
| 0004 | `drivers/media/i2c/ov05c10.c` + Kconfig/Makefile | carried from Linux 7.4 | The 7.3 adaptations are listed in the patch body. **On a 7.4 base: delete this patch** and take upstream's. |
| 0006 | `drivers/hid/hid-acer-aspire-ai.c`, `hid-ids.h` + Kconfig/Makefile | local | 726 lines, 1025:174B (two devices); fan modes as `platform_profile`. `hid-ids.h` is a conflict point. |

## Local, suspend / wake filter

0008 `kernel/power/suspend.c` + `include/linux/suspend.h`, 0009 `pmic_glink.c`/`.h`,
0010 `qcom_battmgr.c` — one mechanism split over three files (`pmic_glink.dark_wake=1`, counters
`dark_wakes`; `qcom_battmgr.dark_wake_capacity`). Report: `kernel-build/wake-filter/REPORT.md`.
**0010 shares `qcom_battmgr.c` with Omarchy's 2133 (preserve charge limits)** — expect a conflict
there on every rebase.

## Vendor / upstream-bound

| # | Author, date | Commit ids | Notes |
|---|---|---|---|
| 0011-0015 | Xilin Wu (Radxa), Sep-Oct 2026 | e648c20a, abe302bc, c6162016, 02a49632, 841f40bb | Iris HFI gen2 for `qcom-va-driver`, pinned to commit 3392309 in `pkgs/qcom-va-driver.nix`; all five land together. |
| 0016-0022 | Antheas Kapenekakis, Nov 16-17 2026 | f338bd37, 2a4f0cc6, 11f22fe0, 0e5b2162, 9e963d4c, 8a420d90, 62c6518b | SPSS (Pluton) TPM stack, built in (`RPMSG_QCOM_GLINK_SPSS`, `QCOM_SPSS_NVM`, `TCG_QCOM_SPSS`, `TCG_QCOM_FTPM`) — the TPM must exist before systemd-cryptsetup. |
| 0023-0028 | Birk Skyum, Dec 5-8 2026 | f36d98c7, 8c2bf9f8, 0952464b; 0026-0028 have none (prepared from working trees) | X1 TPM NVM / Glymur-Mahua. Additive on `qcom_spss_nvm.c` with 0019, not a replacement. |

None of these are Acer-derived (Acer's firmware comes in through `acerFirmware`, never published);
they are Qualcomm/upstream code, so the set is safe for the public `acer-kernel` repo. When a
vendor patch lands upstream, delete it here and let the base carry it.