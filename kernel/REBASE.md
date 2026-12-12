# Rebasing the kernel

Two things move independently: the **base** (kernel.org tarball + Omarchy's 680 patches + config)
and **ours** (`kernel/patches/`, 28 files, `kernel/patches/README.md` for provenance). Change one at
a time; the build happens on GitHub (`acer-kernel`, workflow `kernel`, ~18 min warm cache) and the
result is a release, imported with `acer-kernel-fetch`.

## Procedure

1. **Base bump.** New tarball sha256 in `pkgs/kernel.nix`; new `kernel/patch-order-<n>.txt` copied
   from the new PKGBUILD's source array; new `kernel/config-<v>-omarchy`, then re-derive the trimmed
   tiers (`kernel/config-7.3.6-29-trim`, `-trim-builtin`, `-lean`, and
   `config-7.3.6-29-trim.diffconfig-vs-omarchy` records the delta).
2. **Dry-run before building.** Unpack the tarball, apply the 680 from the recipe dir, then ours:
   ```bash
   while read -r p; do patch -Np1 --fuzz=0 --dry-run < "$recipedir/$p" || break; done < kernel/patch-order-<n>.txt
   for p in kernel/patches/*.patch; do patch -Np1 --fuzz=0 --dry-run < "$p"; done
   ```
   Known conflict points, in the order they will bite: `qcom_battmgr.c` (0010 vs Omarchy 2133),
   `hid-ids.h` (0006), `drivers/media/i2c/*` (0004 — delete on a 7.4 base), `kernel/power/suspend.c`
   and `pmic_glink.c` (0008-0010), `drivers/acpi/platform_profile.c` (0007),
   `drivers/gpu/drm/msm/dp/dp_display.c` (0001), the media/iris HFI files (0011-0015) and the
   firmware/rpmsg/tpm files (0016-0028).
3. **Config asserts.** `pkgs/kernel.nix` asserts the symbols its patches provide, so a vanished
   symbol fails the build rather than shipping a kernel without the fan, camera, keyboard or TPM:
   `EC_ACER_ASPIRE_AI=m`, `VIDEO_OV05C10=m`, `HID_ACER_ASPIRE_AI=m`, `RPMSG_QCOM_GLINK_SPSS`,
   `QCOM_SPSS_NVM`, `TCG_QCOM_SPSS`, `TCG_QCOM_FTPM` (=y), `PSTORE_CONSOLE`, the NixOS/ISO set, and
   the module-signing block (`MODULE_SIG_ALL` → keyless certs, `SYSTEM_EXTRA_CERTIFICATE_SIZE`).
4. **Build, import, switch.** GitHub release → `nix-store --export` of the outputs (including
   `-modules` and `linux-omarchy-config-*`) → `sudo nix-store --import` →
   `nixos-rebuild switch --flake ~/newlaptop/nixos#acer`. A bad kernel rolls back from the
   systemd-boot menu (every switch makes a generation).
5. **Verify.** `smoke/smoke.sh` checks the patched surface (both cameras, `platform_profiles`, EC
   `temp_age_ms`, `dark_wakes`, TPM). `log_buf_len=4M` keeps the log across a hardware reset, which
   is what makes a failed boot diagnosable.
6. **Both variants.** `.#kernel` (everyday, signed) and `.#kernel-lean` (`acer-dev`, unsigned, BTF
   kept) take the same patches, so the lean config must keep every patched symbol too.

## Notes

- Patches apply in filename order; keep the zero padding when adding one (next free: 0029).
- A DT change needs no kernel build: the overlays are compiled by `hardware.deviceTree.overlays`
  (cpp + dtc, see `dts/acer-a16-constants.h`) and chained by NixOS. A pinctrl change does need a
  reboot — the states are applied at probe.
- Module signatures are inserted into the image in postInstall (`insert-sys-cert`), then
  `vmlinuz.efi` is rebuilt; old `Image` files are deleted first.
- Alternative for 0007 worth weighing before an upstream submission: expose `platform_profile`
  from the EC driver (0003) instead of patching the ACPI core. It shrinks the core diff and moves
  the sysfs contract into our own driver; the cost is that power-profiles-daemon then depends on
  the EC driver being loaded.