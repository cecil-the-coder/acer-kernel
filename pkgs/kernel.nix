# Omarchy's linux-omarchy-aarch64 7.3.6-29 kernel, rebuilt with Nix.
#
# Call this with a *cross* package set (build = x86_64-linux, host = aarch64-linux), so the
# kernel compiles on the x86_64 build machine with no emulation.
#
#   src     : linux-7.3.6.tar.xz from kernel.org (sha256 from the PKGBUILD's sha256sums[0])
#   patches : the 680 *.patch files of the PKGBUILD's source=() array (nvidia-* excluded),
#             applied in PKGBUILD order (kernel/patch-order-29.txt) with patch -Np1 --fuzz=0
#   config  : kernel/config-7.3.6-29-trim-builtin (default: the trimmed config with the
#             boot-critical SoC providers built in; kernel/config-7.3.6-29-trim was the previous default; Omarchy's config minus other SoC platforms and
#             non-laptop hardware, every module the laptop loaded kept) or
#             kernel/config-7.3.6-29-omarchy (full), with LOCALVERSION=-nixos-omarchy, then
#             olddefconfig against this toolchain
{
  lib,
  stdenv,
  buildPackages,
  fetchurl,
  callPackage,
  overrideCC,
  path,
  recipes,
  # Compile the kernel through ccache when the build sandbox has a writable cache directory
  # (/var/cache/ccache plus `extra-sandbox-paths = /var/cache/ccache`). Where it is missing
  # the wrapper sets CCACHE_DISABLE and ccache just runs the compiler, so the same derivation
  # builds everywhere, only uncached.
  useCcache ? true,
  ccacheDir ? "/var/cache/ccache",
  # Kernel config to start from (Omarchy's full config, or the trimmed one).
  baseConfig ? ../kernel/config-7.3.6-29-trim-builtin,
  variant ? "trim-builtin",
}:
let
  version = "7.3.6";
  localVersion = "-nixos-omarchy";
  modDirVersion = version + localVersion;
  recipeDir = "${recipes.kernel}/pkgbuilds/linux-omarchy-aarch64";

  tarball = fetchurl {
    url = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${version}.tar.xz";
    sha256 = "8183d475a76a0faffa92d6cd500af421f589dfd0300a0f1060bb875e11d45723";
  };

  # Our own patches, on top of Omarchy's. Applied in the kernel build's own copy of the source
  # (and in the config's small one below), so changing them doesn't rebuild `src` or the DTB.
  ownPatches = map (name: {
    inherit name;
    patch = ../kernel/patches + "/${name}";
  }) (lib.filter (lib.hasSuffix ".patch") (lib.attrNames (builtins.readDir ../kernel/patches)));

  # Patched source tree. Built on the build platform; it is only text.
  src = buildPackages.stdenvNoCC.mkDerivation {
    pname = "linux-omarchy-src";
    version = "${version}-29";
    src = tarball;
    nativeBuildInputs = [ buildPackages.gawk ];
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    patchPhase = ''
      runHook prePatch
      n=0
      while read -r p; do
        [ -n "$p" ] || continue
        patch -Np1 --fuzz=0 -s < "${recipeDir}/$p"
        n=$((n+1))
      done < ${../kernel/patch-order-29.txt}
      echo "applied $n Omarchy patches"
      [ "$n" = 680 ]
      # The PKGBUILD's guard against a silently offset hunk (2140, Surface Pro 11).
      awk '/^static const struct software_node \*ssam_node_group_sp11\[\] = \{/,/^};/' \
        drivers/platform/surface/surface_aggregator_registry.c | grep -q '&ssam_node_hid_kip_oobpair,'
      runHook postPatch
    '';
    installPhase = ''
      cp -a . $out
    '';
  };

  makeFlags = import "${buildPackages.path}/pkgs/os-specific/linux/kernel/common-flags.nix" {
    inherit lib stdenv buildPackages;
  };

  # Omarchy's config, LOCALVERSION changed, resolved with olddefconfig by this toolchain so the
  # kernel build's own `make oldconfig` has nothing left to ask.
  configfile = stdenv.mkDerivation {
    pname = "linux-omarchy-config-${variant}";
    version = modDirVersion;
    # Only what Kconfig reads, not the 96,000-file tree: every Kconfig file, the top-level and
    # arch Makefiles, scripts/, and the files our patches change.
    dontUnpack = true;
    depsBuildBuild = [ buildPackages.stdenv.cc ];
    # Same tools as nixpkgs' kernel build (pkgs/os-specific/linux/kernel/build.nix), so Kconfig's
    # toolchain probes (pahole for BTF, openssl for ML-DSA module signing, ...) see what the
    # real build sees.
    nativeBuildInputs = with buildPackages; [
      bison flex perl bc openssl rsync gmp libmpc mpfr elfutils zstd python3Minimal kmod
      hexdump cpio pahole zlib
    ];
    dontConfigure = true;
    dontFixup = true;
    buildPhase = ''
      mkdir tree
      (
        cd ${src}
        {
          find . -name 'Kconfig*' -type f
          find scripts Makefile arch/arm64/Makefile arch/arm64/configs include/config -type f 2>/dev/null || true
          cat ${lib.concatMapStringsSep " " (p: "${p.patch}") ownPatches} \
            | sed -n 's|^+++ b/||p' | while read -r f; do [ ! -e "$f" ] || echo "$f"; done
        } | sed 's|^\./||' | sort -u | cpio -pdmu --quiet "$OLDPWD/tree"
      )
      cd tree
      chmod -R u+w .
      for p in ${lib.concatMapStringsSep " " (p: "${p.patch}") ownPatches}; do
        patch -Np1 --fuzz=0 < "$p"
      done
      patchShebangs --build scripts
      cp ${baseConfig} .config
      chmod u+w .config
      sc() { scripts/config --file .config "$@"; }
      sc --set-str LOCALVERSION "${localVersion}" -d LOCALVERSION_AUTO
      # UBSAN off: GCC writes each object's full source path into UBSAN's source-location data
      # (no -f*-prefix-map strips it), and nixpkgs compiles the tree inside the `dev` output.
      # That made every module (and the raw Image) reference `dev`, which pulls the source tree
      # and the cross toolchain into the ISO (and gave an out<->dev cycle for `Image`).
      sc -d UBSAN
      # NixOS / live-ISO requirements (already set by Omarchy; asserted here so a future config
      # change cannot silently drop them).
      sc -e DEVTMPFS -e CGROUPS -e BLK_DEV_INITRD -e RD_ZSTD -e EFI_STUB \
         -e SQUASHFS -e SQUASHFS_XZ -e SQUASHFS_ZSTD \
         -m AUTOFS_FS -m ISO9660_FS -e JOLIET -m OVERLAY_FS -m VFAT_FS \
         -e NLS_CODEPAGE_437 -m NLS_ISO8859_1 -m NLS_UTF8 -e BLK_DEV_LOOP -e I2C_CHARDEV
      # Our EC driver (kernel/patches/0003): without it or the fan-feed script the fan stays off.
      sc -m EC_ACER_ASPIRE_AI
      # The webcam (kernel/patches/0004).
      sc -m VIDEO_OV05C10
      # Keyboard extras: mic-mute key and LED, Acer hotkeys (kernel/patches/0006).
      sc -m HID_ACER_ASPIRE_AI
      # Kernel log kept across a hardware reset (modules/acer-pstore.nix: ramoops in RAM).
      sc -e PSTORE_CONSOLE
      # Qualcomm SPSS (Pluton) TPM, Omarchy's stack (kernel/patches/0016-0028). Built in, as
      # Omarchy does: the TPM must be there before systemd-cryptsetup in the initrd. Inert until the
      # device tree describes the SPSS link (modules/acer-tpm.nix, acer.tpm.enable).
      sc -e RPMSG_QCOM_GLINK_SPSS -e QCOM_SPSS_NVM -e TCG_QCOM_SPSS -e TCG_QCOM_FTPM
      # Verifiable module signatures (kernel-build/secureboot/PLAN.md, part 1). nixpkgs signs
      # modules with kmodigest (common-flags.nix: cmd_sign): one key-less certificate per module,
      # which the kernel only trusts once inserted into the image (postInstall below). So: no
      # random build key, ECDSA built in (verifying ecdsa.ko would need ECDSA), and room for the
      # certificates. Same values as nixpkgs' common-config.nix. Only where modules are signed
      # (the everyday kernel; the testing kernel doesn't sign).
      if grep -q '^CONFIG_MODULE_SIG_ALL=y' .config; then
        sc --set-str MODULE_SIG_KEY "" -e CRYPTO_ECDSA -e SYSTEM_EXTRA_CERTIFICATE \
           --set-val SYSTEM_EXTRA_CERTIFICATE_SIZE ${toString (12000 * 260)}
      fi
      make ${lib.escapeShellArgs makeFlags} olddefconfig
      if grep -q '^CONFIG_MODULE_SIG_ALL=y' .config; then
        grep -q '^CONFIG_MODULE_SIG_KEY=""' .config
        for o in CRYPTO_ECDSA SYSTEM_EXTRA_CERTIFICATE; do
          grep -q "^CONFIG_$o=y" .config || { echo "CONFIG_$o lost" >&2; exit 1; }
        done
      fi
      for o in DEVTMPFS CGROUPS SQUASHFS SQUASHFS_XZ SQUASHFS_ZSTD BLK_DEV_LOOP RPMSG_QCOM_GLINK_SPSS QCOM_SPSS_NVM TCG_QCOM_SPSS; do
        grep -q "^CONFIG_$o=y" .config || { echo "CONFIG_$o lost" >&2; exit 1; }
      done
      for o in AUTOFS_FS ISO9660_FS OVERLAY_FS VFAT_FS NLS_UTF8 EC_ACER_ASPIRE_AI VIDEO_OV05C10 HID_ACER_ASPIRE_AI; do
        grep -qE "^CONFIG_$o=[ym]" .config || { echo "CONFIG_$o lost" >&2; exit 1; }
      done
      grep -q '^CONFIG_LOCALVERSION="${localVersion}"' .config
      ! grep -q '^CONFIG_UBSAN=y' .config
      scripts/diffconfig ${../kernel/config-7.3.6-29-omarchy} .config > config.diff || true
    '';
    installPhase = ''
      mkdir -p $out
      cp .config $out/config
      cp config.diff $out/diffconfig-vs-omarchy
    '';
  };
  # nixpkgs' ccacheWrapper (ccache.links around the unwrapped cross gcc, inside the normal cc
  # wrapper), with the settings in the wrapper script instead of a global ccache.conf.
  #   base_dir /build: the kernel builds in /build/build (O=) from /build/source, so paths are
  #     rewritten relative and stay stable across derivations.
  #   hash_dir off: the compile dir is the same anyway.
  #   sloppiness random_seed: the cc wrapper passes -frandom-seed=<output hash>, which changes
  #     with every config change; time_macros etc. as usual for kernel builds.
  # Direct mode misses after a Kconfig change (every file -includes autoconf.h); ccache then
  # falls back to the preprocessor hash, which only differs for files that use a changed option.
  ccacheConfig = ''
    if [ -d ${ccacheDir} ] && [ -w ${ccacheDir} ]; then
      export CCACHE_DIR=${ccacheDir}
      export CCACHE_BASEDIR=/build
      export CCACHE_NOHASHDIR=1
      export CCACHE_SLOPPINESS=random_seed,time_macros,include_file_mtime,include_file_ctime,locale,pch_defines,system_headers
      export CCACHE_COMPRESS=1
      export CCACHE_MAXSIZE=20G
      export CCACHE_UMASK=002
    else
      export CCACHE_DISABLE=1
    fi
  '';
  kernelStdenv =
    if useCcache then
      overrideCC stdenv (
        buildPackages.ccacheWrapper.override {
          inherit (stdenv) cc;
          extraConfig = ccacheConfig;
        }
      )
    else
      stdenv;
  linuxManualConfig = callPackage "${path}/pkgs/os-specific/linux/kernel/build.nix" {
    stdenv = kernelStdenv;
  };
in
{
  inherit configfile src kernelStdenv;
  kernel = (linuxManualConfig {
    inherit version modDirVersion src;
    kernelPatches = ownPatches;
    configfile = "${configfile}/config";
    # The config is a build product; reading it for NixOS's kernel-config assertions is an
    # import-from-derivation of an x86_64-built derivation, so no aarch64 machine is needed.
    allowImportFromDerivation = true;
    extraMeta.branch = "7.3";
    # Omarchy's config builds the EFI zboot image (CONFIG_EFI_ZBOOT=y, zstd), and that is what
    # the laptop boots. The raw `Image` target also fails here: Nix finds a reference to the
    # `dev` output (the in-store source tree) inside the uncompressed image, which makes an
    # out <-> dev reference cycle. GRUB >= 2.12 boots zboot PE images on arm64.
    target = "vmlinuz.efi";
  }).overrideAttrs (old: {
    # nixpkgs unpacks the source inside the `dev` output ($dev/lib/modules/<ver>/source) and
    # compiles from there, so every -I path contains the dev output's hash, which changes with
    # any config change: ccache then misses on every file. Compile from a fixed path instead
    # (/build/kernel-src; ccache's base_dir /build makes it relative) and put the tree back
    # before installPhase, which trims it into $dev as before and regenerates build/Makefile
    # and build/source for the final location (`make outputmakefile` in postInstall).
    preConfigure = (old.preConfigure or "") + ''
      kernelSrcStore="$PWD"
      cd /
      mv -- "$kernelSrcStore" "$NIX_BUILD_TOP/kernel-src"
      cd "$NIX_BUILD_TOP/kernel-src"
    '';
    preInstall = ''
      cd /
      mv -- "$NIX_BUILD_TOP/kernel-src" "$kernelSrcStore"
      cd "$kernelSrcStore"
    '' + (old.preInstall or "");
    # Insert the modules' kmodigest certificates into vmlinux and rebuild the boot image, so the
    # kernel can verify its modules (see the config above). What nixpkgs' rebuild-image.nix does
    # as a separate derivation, done here so `out` stays one ordinary output. Runs before
    # nixpkgs' own postInstall, which merges the .cer files into modules.cer and trims the tree.
    postInstall = ''
      if grep -q '^CONFIG_MODULE_SIG_ALL=y' "$buildRoot/.config"; then
        cerDir="$modules/lib/modules/${modDirVersion}"
        (cd "$cerDir" && sed 's/$/.cer/' modules.order | xargs -d'\n' cat) > "$NIX_BUILD_TOP/modules.cer"
        echo "inserting $(wc -c < "$NIX_BUILD_TOP/modules.cer") bytes of module certificates"
        "$buildRoot/scripts/insert-sys-cert" -b "$buildRoot/vmlinux" -c "$NIX_BUILD_TOP/modules.cer"
        # make treats vmlinux as unchanged (--assume-old), so it would keep the Image built
        # before the insertion: remove the image files so they are made from the new vmlinux.
        rm -f "$buildRoot"/arch/arm64/boot/Image "$buildRoot"/arch/arm64/boot/Image.* \
              "$buildRoot"/arch/arm64/boot/vmlinuz*
        make "''${makeFlags[@]}" 'MAKE=$(MAKE_COMMAND) --assume-old=vmlinux' vmlinuz.efi
        cp -f "$buildRoot/arch/arm64/boot/vmlinuz.efi" "$out/vmlinuz.efi"
      fi
    '' + (old.postInstall or "");
  });
}
