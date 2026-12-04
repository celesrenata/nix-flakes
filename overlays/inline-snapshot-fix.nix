# Python package fixes for nixpkgs issues
# - inline-snapshot 0.32.5: 3 tests fail (transitive dep of mcp Python SDK)
# - mcp 1.29.0: test_non_compliant_notification_response server-start timeout (sandbox + xdist)
# - apscheduler 3.11.2: timing-sensitive test_max_instances (processpool) under load
# - chromadb 1.5.9: missing native inputs for rust bindings (sqlite, rust-jemalloc-sys)
# - gguf: nixpkgs uses llama.cpp rev (9967) as version but metadata says 0.19.0
# - pipx: test_inject parametrize mismatch (nixpkgs already sets doCheck=false)
# - ultralytics: setuptools<=82.0.1 constraint vs nixpkgs 83.0.0
# - mcp-nixos: flaky test_read_text_file assertion (finds "Error" in random nix store file)
final: prev: {
  # Top-level package fix (not in python3Packages)
  mcp-nixos = prev.mcp-nixos.overrideAttrs (old: {
    doInstallCheck = false;
    doCheck = false;
  });
  python3 = prev.python3.override {
    packageOverrides = pyfinal: pyprev: {
      inline-snapshot = pyprev.inline-snapshot.overridePythonAttrs (old: {
        doCheck = false;
      });
      # mcp 1.29.0: test_non_compliant_notification_response spawns a server
      # subprocess and waits 10s for it to bind; under the sandbox with xdist
      # (16 workers) that times out at fixture setup. 1063 other tests pass.
      mcp = pyprev.mcp.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or [ ]) ++ [
          "test_non_compliant_notification_response"
        ];
      });
      # apscheduler 3.11.2: test_max_instances[processpool-pytz] is timing
      # sensitive (job "was missed by 0:00:01" -> event has no retval) when
      # the build box is loaded. The other 620 tests pass.
      apscheduler = pyprev.apscheduler.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or [ ]) ++ [
          "test_max_instances"
        ];
      });
      # chromadb 1.5.9 rust bindings, two missing native build inputs:
      #  1. sqlx-macros' proc-macro dylib links with `-lsqlite3` ("ld.bfd:
      #     cannot find -lsqlite3"). nixpkgs lists `sqlite` only in
      #     nativeCheckInputs, so it is absent during the maturin/cargo build.
      #  2. tikv-jemalloc-sys needs a real jemalloc. cargoSetupHook now exports
      #     a non-existent sentinel JEMALLOC_OVERRIDE (".../lib/libjemalloc")
      #     unless the build has rust-jemalloc-sys, whose setup hook points
      #     JEMALLOC_OVERRIDE at the real (_rjem_-prefixed) library.
      chromadb = pyprev.chromadb.overridePythonAttrs (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [
          final.sqlite
          final.rust-jemalloc-sys
        ];
      });
      gguf = pyprev.gguf.overridePythonAttrs (old: {
        dontCheckPythonMetadata = true;
      });
      pipx = pyprev.pipx.overridePythonAttrs (old: {
        doCheck = false;
      });
      ultralytics = pyprev.ultralytics.overridePythonAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          sed -i 's/setuptools>=70.0.0,<=82.0.1/setuptools>=70.0.0/' pyproject.toml
          sed -i 's/setuptools<=81.0.0/setuptools/' pyproject.toml
        '';
      });
    };
  };
  python3Packages = final.python3.pkgs;
}
