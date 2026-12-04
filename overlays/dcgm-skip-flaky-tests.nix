# dcgm-skip-flaky-tests
#
# dcgm 4.3.1 runs its CTest suite under `doCheck` (ctestCheckHook) in the
# nixpkgs derivation.
#
# History: on an earlier nixpkgs pin only three tests failed in the sandbox
# (ChildProcess GetStdErrBuffer..., "Ignore error codes validation tests",
# PluginLib::SetIgnoreErrorCodesParam) and were added to `disabledTests`.
#
# On the current pin (catch2_3 3.16.1) ALL 408 tests fail in ~0.03s each with:
#
#     Error(s) in input:
#       Unrecognised token: --colour-mode;ansi
#
# i.e. the Catch2 test binaries receive "--colour-mode;ansi" as a single
# semicolon-joined argument (CMake list not split by the registered test
# command), so no test body ever executes. This is a test-harness/arg-passing
# incompatibility between dcgm's CTest registration and the Catch2 in this
# nixpkgs, not a defect in the dcgm daemon consumed by esnixi/monitoring.nix,
# and excluding tests by name cannot help because every test is affected.
#
# Skip the check phase entirely. Remove this once nixpkgs' dcgm (or its
# Catch2 integration) is fixed upstream and the suite passes again.
final: prev: {
  dcgm = prev.dcgm.overrideAttrs (old: {
    doCheck = false;
  });
}
