# lan-mouse: supply system libgit2
#
# lan-mouse 0.11.0 pulls in the `libgit2-sys` crate (via its git-backed
# config). nixpkgs' cargoSetupHook exports LIBGIT2_NO_VENDOR to steer the
# crate at the SYSTEM libgit2 (its cargoUseSystemLibs() policy), but the
# nixpkgs lan-mouse expression never adds libgit2 to buildInputs — so the
# build aborts:
#
#   libgit2-sys build.rs:45: The environment variable `LIBGIT2_NO_VENDOR`
#   has been set but no compatible system libgit2 could be found.
#
# libgit2-sys 0.18.3 requires libgit2 >=1.9.2,<1.10.0; this pin ships
# libgit2 1.9.7, which satisfies it. The Nix-idiomatic fix is to honour the
# system-libs policy by providing the library (pkg-config is already a
# nativeBuildInput). Remove once nixpkgs' lan-mouse carries libgit2.
final: prev: {
  lan-mouse = prev.lan-mouse.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ final.libgit2 ];
  });
}
