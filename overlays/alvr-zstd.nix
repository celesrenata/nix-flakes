# alvr: supply system zstd
#
# alvr 20.14.1 vendors a zstd-using crate (via its updated networking/
# compression deps). nixpkgs' cargoSetupHook steers zstd-sys at the SYSTEM
# libzstd (it exports ZSTD_SYS_USE_PKG_CONFIG=1), but the nixpkgs alvr
# expression never adds zstd to buildInputs, so the build panics:
#
#   zstd-sys build.rs: The system library `libzstd` required by crate
#   `zstd-sys` was not found.
#
# pkg-config is already a nativeBuildInput; the Nix-idiomatic fix is to supply
# the system library the hook points it at. Remove once nixpkgs' alvr carries
# zstd in buildInputs.
#
# NOTE: a previous version of this overlay also did `prev.alvr.override {
# cudaPackages = prev.cudaPackages_13; }`, but (a) it was never registered in
# overlays/default.nix so it never applied, and (b) the current nixpkgs alvr
# package takes no `cudaPackages` argument (ALVR uses ffmpeg/vulkan, not CUDA),
# so that override fails to evaluate. Dropped it as invalid and inert.
final: prev: {
  alvr = prev.alvr.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ final.zstd ];
  });
}
