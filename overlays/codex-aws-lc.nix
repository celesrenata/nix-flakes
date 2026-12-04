# codex: supply system AWS-LC and zstd
#
# codex 0.167.0 vendors two native crates that nixpkgs' cargoSetupHook steers
# at SYSTEM libraries via its cargoUseSystemLibs() policy, but the nixpkgs
# codex expression never provisions them:
#
#   1. aws-lc-sys (rustls' aws-lc-rs TLS backend): the hook sets
#      AWS_LC_SYS_USE_SYSTEM=1; codex ships only openssl, which aws-lc-sys
#      probes and rejects (no AWS-LC base.h), so it panics "requires a
#      system-installed AWS-LC, but none was found".
#   2. zstd-sys: the hook sets ZSTD_SYS_USE_PKG_CONFIG=1; with no zstd in
#      buildInputs, pkg-config can't find libzstd and the build aborts.
#   3. onig_sys: the hook sets RUSTONIG_SYSTEM_LIBONIG=1; with no oniguruma
#      in buildInputs it can't find libonig and the build aborts.
#   4. libsqlite3-sys: the hook sets LIBSQLITE3_SYS_USE_PKG_CONFIG=1, so the
#      final link needs system sqlite ("cannot find -lsqlite3" otherwise).
#
# pkg-config and cmake are already native inputs; the Nix-idiomatic fix is to
# satisfy the system-libs policy by supplying these libraries. Remove once
# nixpkgs' codex carries aws-lc + zstd + oniguruma + sqlite in buildInputs.
final: prev: {
  codex = prev.codex.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [
      final.aws-lc
      final.zstd
      final.oniguruma
      final.sqlite
    ];
  });
}
