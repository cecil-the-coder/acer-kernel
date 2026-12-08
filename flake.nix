{
  description = "Linux kernel for the Acer Aspire 16 AI A16-11MT (Snapdragon X, x1p42100)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      # Cross-compiled from x86_64, so the store path is the same wherever it is built.
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      recipes = pkgs.callPackage ./pkgs/omarchy-recipes.nix { };
      kernelSet =
        args: pkgs.pkgsCross.aarch64-multiplatform.callPackage ./pkgs/kernel.nix ({ inherit recipes; } // args);
      everyday = kernelSet { };
      lean = kernelSet {
        baseConfig = ./kernel/config-7.3.6-29-lean;
        variant = "lean";
      };
    in
    {
      packages.x86_64-linux = {
        kernel = everyday.kernel;
        kernelConfig = everyday.configfile;
        kernel-lean = lean.kernel;
        kernelConfig-lean = lean.configfile;
      };
    };
}
