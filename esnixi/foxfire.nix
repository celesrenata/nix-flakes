{ config, lib, pkgs, ... }:
# foxfire.nix -- FOXFIRE: the primary Qwen4-35B-A3B inference endpoint on the 5090 (Basalt, R0M-KV), its compatibility front, telemetry and the
# GPU experiment queue (gpuq). Source of truth: the qwen-4-35b-a3b-rtx-5090 repo (deploy/foxfire, tools/gpuq). Experimental homelab deployment:
# the model's fidelity gates v1/v2 are FAIL; this is not a qualification.
#
# FOXFIRE is the only engine on the 5090 (Inkling and the Qwen 3.8 engine were removed 2026-12-14). OmniRoute reaches it over WireGuard
# through omniroute-foxfire-proxy (192.168.133.3:18081 -> the loopback front).
# The queue runner (foxfire-gpuq) stops whichever engine holds the card before a job and starts foxfire-qwen4 again as soon as nothing is queued.
# Engine binaries are store paths built by the FOXFIRE flake on the Gremlins and imported here (rooted in /var/lib/foxfire/gcroots); a profile
# pins one with its sha256, which the launcher checks before it starts.
let
  cfg = config.my.foxfire;
  p = cfg.profiles.${cfg.profile};
  serveEnv = "/nix/store/mq61277ykd8r0ch4xd4y2bwz15kkr4sr-python3-3.14.10-env";   # the measured serve interpreter (rooted)
  py = "${pkgs.python3}/bin/python3";
  launcher = pkgs.writeShellScript "foxfire-qwen4-run" ''
    set -eu
    export PATH=/run/current-system/sw/bin:$PATH LD_LIBRARY_PATH=/run/opengl-driver/lib CUDA_MODULE_LOADING=LAZY CUDA_VISIBLE_DEVICES=0 HOME=/var/lib/foxfire/service-home
    mkdir -p "$HOME"
    [ "$(sha256sum ${p.engine}/bin/basalt | cut -d' ' -f1)" = "${p.engineSha256}" ] || { echo "foxfire: engine hash differs from profile ${cfg.profile}" >&2; exit 2; }
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg v}") p.env)}
    exec ${p.engine}/bin/basalt serve ${p.pack} --python ${serveEnv}/bin/python3 --host 127.0.0.1 --port ${toString cfg.enginePort} --alias ${cfg.modelId} ${lib.escapeShellArgs p.flags}
  '';
  profileType = lib.types.submodule {
    options = {
      engine = lib.mkOption { type = lib.types.str; description = "Engine store path (a string: built elsewhere, rooted under /var/lib/foxfire/gcroots)."; };
      engineSha256 = lib.mkOption { type = lib.types.str; description = "sha256 of bin/basalt; the launcher refuses another binary."; };
      pack = lib.mkOption { type = lib.types.str; default = "/var/lib/foxfire/packs-candidates/kaushikvira-3d7ac372/Qwen4-35B-A3B-NVFP4.basalt"; };
      flags = lib.mkOption { type = lib.types.listOf lib.types.str; };
      env = lib.mkOption { type = lib.types.attrsOf lib.types.str; default = { }; };
      note = lib.mkOption { type = lib.types.str; default = ""; };
    };
  };
  afEnv = { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QWEN4_NATIVE_WINDOW_ROWS = "1"; BASALT_QWEN4_AS04_LANE1_WS = "1"; BASALT_QWEN4_AS04_LANE1_VMM = "1";
            BASALT_QWEN4_AS04_SPEC_ROWS = "1"; BASALT_QWEN4_AS04_GRAPH_MIB = "0"; };
  measuredFlags = [ "--max-context" "149504" "--max-running" "6" "--spec" "8" "--kv" "nvfp4" "--greedy" "--gpu" "0" "--vram-reserve-mib" "1024" "--drafter" "dflash2" ];
in
{
  options.my.foxfire = {
    enable = lib.mkEnableOption "FOXFIRE (engine, front, telemetry, gpuq)";
    boot = lib.mkOption { type = lib.types.bool; default = true; description = "Start the FOXFIRE engine at boot (and keep Inkling off at boot)."; };
    profile = lib.mkOption { type = lib.types.str; default = "f8h-hc16x256k"; description = "The engine profile foxfire-qwen4 runs (a key of profiles)."; };
    modelId = lib.mkOption { type = lib.types.str; default = "qwen4-35b-a3b"; description = "The model id the engine reports."; };
    legacyAliases = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "Request aliases the front maps to modelId; responses always name modelId. None since 2026-12-14 (qwen4-35b-a3b only)."; };
    enginePort = lib.mkOption { type = lib.types.port; default = 18083; };
    frontPort = lib.mkOption { type = lib.types.port; default = 18081; description = "Loopback port of the front (the OmniRoute socat forwards 192.168.133.3:18081 here)."; };
    profiles = lib.mkOption {
      type = lib.types.attrsOf profileType;
      default = {
        c072w-d8 = {
          engine = "/nix/store/gwhkwybh9kp07q4585b5fz79j5vg5lkg-basalt-qwen4-oc-c072w-0.7.2";
          engineSha256 = "9450ff8aceb5086230654e7d0724700e9d8cabdb9072bc9ac616744f052cd7e5";
          flags = measuredFlags ++ [ "--health-loading" "503" ];
          env = { BASALT_QWEN4_PROMPT_WHOLE = "1"; };
          note = "OVERCLOCK winner: 0.7.2 + readiness + bounded MTP + one-part prompt reads; 1,563 / 1,569 / 1,567 validated tasks per GPU-hour";
        };
        # CROWN release closeout CR-15 (docs/crown/CR15_RESULTS.md): basalt-crown-rc2 (crown-rc + #2378, #2436 prefill cancel sync, #2415) with --prefill 8192.
        # Qualified as release compatibility configuration (R0M-KV pack; Gate v1/v2 FAIL; no accuracy claim). Rollback: profile c072w-d8. LEVIATHAN: kept selectable as the FP32 rollback of f8d-pf8192.
        crown-rc2-pf8192 = {
          engine = "/nix/store/x0rs6pki3cf8ysrdq3pw4y7xx4izwbvb-basalt-qwen4-crown-rc2-0.7.2";
          engineSha256 = "549178402b3502e8d4b14c89157b93f59b97e69d930aad5a5883dc3ce88504ec";
          flags = measuredFlags ++ [ "--prefill" "8192" "--health-loading" "503" ];
          env = { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QSA_FP8_BUDGET_MULT = "1"; };
          note = "CROWN CR-15 Rp: rc2 + --prefill 8192; 1,582.8 median validated tasks per GPU-hour (1.0147 x c072w-d8 matched), 147/185, cancel fix #2436";
        };
        # PHOENIX profile H (docs/phoenix/CAPACITY_PROFILE.md): the qualified high-capacity long-context profile, rc2 with BASIN tiering at the FP32 indexer:
        # 16 x 262,144 = 4,194,304 logical tokens, all 10,240 experts resident; corpus 147/185 (same ids as the default), E4 706/720, single-stream 1.002x,
        # but 0.834x validated productivity on the prompt-heavy corpus, so it is selectable, not the default and not routed automatically.
        crown-rc2-hc16x256k = {
          engine = "/nix/store/x0rs6pki3cf8ysrdq3pw4y7xx4izwbvb-basalt-qwen4-crown-rc2-0.7.2";
          engineSha256 = "549178402b3502e8d4b14c89157b93f59b97e69d930aad5a5883dc3ce88504ec";
          flags = [ "--max-context" "262144" "--max-running" "16" "--slot-contexts" "262144x16" "--kv-resident" "20480" "--kv-ram-pool-mib" "49152"
                    "--kv" "nvfp4" "--spec" "8" "--drafter" "dflash2" "--greedy" "--gpu" "0" "--vram-reserve-mib" "128" "--prefill" "8192"
                    "--expert-profile" "/nix/store/r0sqhl7xdhhmy74r6wqcd78vqwr7cpay-basalt-qwen4-upstream-ref-0.6.2/data/profiles/qwen4exp-40x256.prof"
                    "--health-loading" "503" ];
          env = afEnv // { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QSA_FP8_BUDGET_MULT = "1"; };
          note = "PHOENIX profile H: rc2 16x262144 tiered FP32 (4.19M logical tokens), qualified high-capacity profile; not the default";
        };
        # LEVIATHAN ASCENDANT (docs/leviathan-ascendant/DEPLOYMENT.md): FP8 indexer with the doubled decode/verify selection budget (basalt-phx-fp8b, patches/phoenix/fp8-budget).
        # Accepted trade-off (owner): E4 703/720 and a 128K-bucket watch item (RETRIEVAL_AND_CORRECTNESS.md); FP32 rc2 profiles stay selectable as rollback.
        f8d-pf8192 = {
          engine = "/nix/store/7rza1raywz8fccisvpj7zhbjw4anjdc9-basalt-qwen4-phx-fp8b-0.7.2";
          engineSha256 = "db185cb2f09a17d3cdc45befe45ae974f2fd5bdcbed456661b7100a5c9d02d37";
          flags = measuredFlags ++ [ "--prefill" "8192" "--indexer-fp8" "--health-loading" "503" ];
          env = { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QSA_FP8_BUDGET_MULT = "1"; };
          note = "FOXFIRE F8-D (maximum engineering productivity profile): rc2 line + FP8 indexer at the 4096-cell budget; 6 x 149,504; 148/185 corpus, 1,628 validated tasks/GPU-h (1.029 x rc2)";
        };
        # FP8 high-capacity profiles use basalt-phx-fp8h (fp8b + the prompt-path ring knob) with BASALT_QWEN4_OWN_MIN_RING=1 (ring depth 33, chunk stays 8192).
        f8h-hc16x256k = {
          engine = "/nix/store/rz4xlqhchivq1b85z0kmv9icxlb9l794-basalt-qwen4-phx-fp8h-0.7.2";
          engineSha256 = "14b9ff527b01aedc89ba93de775f85a227b3022d721e174355aa97bbd159f32b";
          flags = [ "--max-context" "262144" "--max-running" "16" "--slot-contexts" "262144x16" "--kv-resident" "40960" "--kv-ram-pool-mib" "49152"
                    "--kv" "nvfp4" "--spec" "8" "--drafter" "dflash2" "--greedy" "--gpu" "0" "--vram-reserve-mib" "128" "--prefill" "8192" "--indexer-fp8" "--vision" "dynamic"
                    "--expert-profile" "/nix/store/r0sqhl7xdhhmy74r6wqcd78vqwr7cpay-basalt-qwen4-upstream-ref-0.6.2/data/profiles/qwen4exp-40x256.prof"
                    "--health-loading" "503" ];
          env = afEnv // { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QWEN4_OWN_MIN_RING = "1"; };
          note = "FOXFIRE release default F8-H: 16 x 262,144 (4.19M logical tokens), FP8 indexer (2048/4096-cell budgets), ring 33; 148/185 corpus, zero expert-cache loans on the six-worker corpus; image input on (--vision dynamic)";
        };
        f8-20x256k = {
          engine = "/nix/store/rz4xlqhchivq1b85z0kmv9icxlb9l794-basalt-qwen4-phx-fp8h-0.7.2";
          engineSha256 = "14b9ff527b01aedc89ba93de775f85a227b3022d721e174355aa97bbd159f32b";
          flags = [ "--max-context" "262144" "--max-running" "20" "--slot-contexts" "262144x20" "--kv-resident" "40960" "--kv-ram-pool-mib" "49152"
                    "--kv" "nvfp4" "--spec" "8" "--drafter" "dflash2" "--greedy" "--gpu" "0" "--vram-reserve-mib" "128" "--prefill" "8192" "--indexer-fp8"
                    "--expert-profile" "/nix/store/r0sqhl7xdhhmy74r6wqcd78vqwr7cpay-basalt-qwen4-upstream-ref-0.6.2/data/profiles/qwen4exp-40x256.prof"
                    "--health-loading" "503" ];
          env = afEnv // { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QWEN4_OWN_MIN_RING = "1"; };
          note = "FOXFIRE F8-20: 20 x 262,144 (5.24M logical tokens) FP8, 10,240 experts resident; qualified selectable (maximum qualified concurrency), loans persist at 20 sessions; not routed automatically";
        };
        f8-12x1m = {
          engine = "/nix/store/rz4xlqhchivq1b85z0kmv9icxlb9l794-basalt-qwen4-phx-fp8h-0.7.2";
          engineSha256 = "14b9ff527b01aedc89ba93de775f85a227b3022d721e174355aa97bbd159f32b";
          flags = [ "--max-context" "1048576" "--max-running" "12" "--slot-contexts" "1048576x12" "--kv-resident" "40960" "--kv-ram-pool-mib" "70000"
                    "--kv" "nvfp4" "--spec" "8" "--drafter" "dflash2" "--greedy" "--gpu" "0" "--vram-reserve-mib" "128" "--prefill" "8192" "--indexer-fp8"
                    "--expert-profile" "/nix/store/r0sqhl7xdhhmy74r6wqcd78vqwr7cpay-basalt-qwen4-upstream-ref-0.6.2/data/profiles/qwen4exp-40x256.prof"
                    "--health-loading" "503" ];
          env = afEnv // { BASALT_QWEN4_PROMPT_WHOLE = "1"; BASALT_QWEN4_OWN_MIN_RING = "1"; };
          note = "FOXFIRE F8-12M EXPERIMENTAL: 12 x 1,048,576 (12.58M logical tokens), 70,000 MiB pinned KV pool; RAM-guard request failure observed, retrieval not fully qualified; selectable only";
        };
        # AFTERSHOCK arm F (HAWKEYE port + narrow verifier switch + AS-04 memory switches + AS-03 PAD+HALF + #2123). Selectable, not the
        # default: production stays c072w-d8 until AS-06 justifies a replacement (docs/aftershock/AFTERSHOCK_REPORT.md).
        af-balanced = {
          engine = "/nix/store/7yi0zzqvnbqyqcbnhn8z6hsjzn885gpq-basalt-qwen4-as06-f-0.7.2";
          engineSha256 = "dcf154e893d83193d1327252237d97392bad4ccd2055e0b9dd3a441086f3c619";
          flags = measuredFlags ++ [ "--health-loading" "503" ];   # production reserve (1024 MiB), FP32 indexer, 149,504 context
          env = afEnv;
          note = "AFTERSHOCK F balanced: production reserve and context, FP32 indexer";
        };
        af-maxcap = {
          engine = "/nix/store/7yi0zzqvnbqyqcbnhn8z6hsjzn885gpq-basalt-qwen4-as06-f-0.7.2";
          engineSha256 = "dcf154e893d83193d1327252237d97392bad4ccd2055e0b9dd3a441086f3c619";
          flags = [ "--max-context" "262144" "--max-running" "6" "--spec" "8" "--kv" "nvfp4" "--greedy" "--gpu" "0" "--vram-reserve-mib" "128"
                    "--drafter" "dflash2" "--indexer-fp8" "--health-loading" "503" ];
          env = afEnv;
          note = "AFTERSHOCK F maximum capacity: EXPERIMENTAL capacity testing only (128 MiB reserve, FP8 indexer, six x 262,144); not for production until sustained allocation stability is established";
        };
        integrated-d8 = {
          engine = "/nix/store/6inkjaawc0b8m87fh6s1w7ck49wjq5il-basalt-qwen4-integrated-0.7.0";
          engineSha256 = "430c86247ef03fe404245e8d183da8b896ad50b2216ab85f296717ed0ae1df9c";
          flags = measuredFlags;
          note = "ASCEND-01 winner (rollback): 1,481 / 1,484 / 1,478";
        };
      };
    };
  };
  config = lib.mkIf cfg.enable {
    assertions = [ { assertion = cfg.profiles ? ${cfg.profile}; message = "my.foxfire.profile ${cfg.profile} is not in my.foxfire.profiles"; } ];
    environment.etc."foxfire/profile".text = "${cfg.profile}\n${p.note}\n";
    systemd.tmpfiles.rules = [ "d /var/lib/foxfire/telemetry 0755 root root -" "d /var/lib/foxfire/service-home 0755 root root -" ];
    systemd.services.foxfire-qwen4 = {
      description = "FOXFIRE primary inference engine (Qwen4-35B-A3B, profile ${cfg.profile}); experimental, gate v1/v2 FAIL";
      after = [ "network.target" ];
      wants = [ "foxfire-front.service" "foxfire-telemetry.service" ];
      wantedBy = lib.optional cfg.boot "multi-user.target";
      serviceConfig = { ExecStart = launcher; Restart = "on-failure"; RestartSec = 10; KillSignal = "SIGINT"; TimeoutStartSec = 300; TimeoutStopSec = 90; LimitCORE = 0; };
    };
    systemd.services.foxfire-front = {
      description = "FOXFIRE compat front on 127.0.0.1:${toString cfg.frontPort} (readiness from model state, legacy aliases, request tool permissions, metadata telemetry)";
      bindsTo = [ "foxfire-qwen4.service" ]; after = [ "foxfire-qwen4.service" ]; partOf = [ "foxfire-qwen4.service" ];
      serviceConfig = {
        ExecStart = "${py} ${./foxfire/compat_proxy.py} --listen 127.0.0.1:${toString cfg.frontPort} --upstream 127.0.0.1:${toString cfg.enginePort} --engine-model ${cfg.modelId} --legacy=${lib.concatStringsSep "," cfg.legacyAliases} --telemetry /var/lib/foxfire/telemetry/http.jsonl";
        Restart = "always"; RestartSec = 3;
      };
    };
    systemd.services.foxfire-telemetry = {
      description = "FOXFIRE engine telemetry (per-request metadata from the engine's done lines; no prompt or response text)";
      bindsTo = [ "foxfire-qwen4.service" ]; after = [ "foxfire-qwen4.service" ]; partOf = [ "foxfire-qwen4.service" ];
      path = [ pkgs.systemd ];
      serviceConfig = { ExecStart = "${py} ${./foxfire/telemetry.py} follow foxfire-qwen4 /var/lib/foxfire/telemetry/requests.jsonl"; Restart = "always"; RestartSec = 5; };
    };
    systemd.services.foxfire-gpuq = {
      description = "FOXFIRE GPU experiment queue runner (one job at a time; resumes foxfire-qwen4 when the queue is empty)";
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.bash pkgs.coreutils pkgs.util-linux pkgs.procps pkgs.systemd pkgs.findutils pkgs.gnugrep pkgs.gnused ];
      serviceConfig = { ExecStart = "${pkgs.bash}/bin/bash ${./foxfire/gpuq-runner.sh}"; Restart = "always"; RestartSec = 5; KillMode = "process"; };
    };
    environment.systemPackages = [ (pkgs.writeShellScriptBin "gpuq" ''exec ${pkgs.bash}/bin/bash ${./foxfire/gpuq} "$@"'') ];
    # OmniRoute (remote, over WireGuard) reaches the front through the tunnel IP only; the engine and front stay on loopback.
    systemd.services.omniroute-foxfire-proxy = {
      description = "Expose the FOXFIRE front (loopback ${toString cfg.frontPort}) only through the OmniRoute WireGuard tunnel";
      after = [ "wireguard-omniroute.service" ];
      wants = [ "wireguard-omniroute.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.socat}/bin/socat TCP-LISTEN:${toString cfg.frontPort},bind=192.168.133.3,reuseaddr,fork TCP:127.0.0.1:${toString cfg.frontPort}";
        Restart = "always"; RestartSec = "10s";
      };
    };
  };
}
