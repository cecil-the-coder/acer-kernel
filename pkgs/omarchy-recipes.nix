# Pinned Omarchy package recipes (github.com/omacom/omarchy-pkgs). Only the directories we
# use are checked out.
{ fetchFromGitHub }:
{
  # linux-omarchy-aarch64 7.3.6-29: the 680 kernel patches and config.aarch64.
  kernel = fetchFromGitHub {
    owner = "omacom";
    repo = "omarchy-pkgs";
    rev = "b8959d838cfd1191571df140e0e42921865dc1d0";
    sparseCheckout = [ "pkgbuilds/linux-omarchy-aarch64" ];
    hash = "sha256-1tbh3VKsAVfjia0YFJotSPMcgORUypCMCE75tyeyPL4=";
  };
  # linux-omarchy-dtbs 7.3-106 (rebuilt against 7.3.6-29) and ath12k-board-fallback 1-5.
  dtbs = fetchFromGitHub {
    owner = "omacom";
    repo = "omarchy-pkgs";
    rev = "974443b55dc1a2a6fa292332605bd5f89f33a343";
    sparseCheckout = [
      "pkgbuilds/linux-omarchy-dtbs"
      "pkgbuilds/ath12k-board-fallback"
    ];
    hash = "sha256-pVF+ompeQtDT61N5n6XCSLbEePxi31Frz1EfOb7/3wo=";
  };
}
