{ config, lib, pkgs, inputs, ... }:
# inkling2-engine.nix -- Basalt serving Inkling 2 Mini on the 5090, a thin wrapper around the
# inkling-2-mini-rtx-5090 flake's module (inputs.inkling2.nixosModules.default). Mirrors qwen3-engine.nix.
#
# The boot engine is my.engines.inkling2Native.bootEngine (default inkling since 2026-11-29: Inkling replaces Qwen on
# the 5090; Qwen stays installed as the rollback). At runtime `inkling2-engine-switch switch qwen|inkling` drains the
# outgoing engine, stops it, verifies the 5090 lease is free, starts
# Inkling, checks health and model identity, turns OmniRoute routing over, and restores Qwen if any step fails.
# Both engines never hold the GPU together (the lease /run/arcane-gpu/5090.lock). Default off.
let
  cfg = config.my.engines.inkling2Native;
in
{
  imports = [ inputs.inkling2.nixosModules.default ];
  options.my.engines.inkling2Native = {
    enable = lib.mkEnableOption "the Inkling 2 Mini unit and the inkling2-engine-switch command (the unit is never started at boot)";
    profile = lib.mkOption {
      type = lib.types.enum [ "nvfp4f6-4x160k" "fp8-4x120k" "nvfp4f6-4x200k-dkv" "nvfp4f6-4x240k-af6" "nvfp4f6-6x256k-af6" "nvfp4f6-6x256k-af6-dkv4" "nvfp4f6-6x256k-af6-pool" ];
      default = "nvfp4f6-4x160k";
      description = "nvfp4f6-4x160k: the frozen canary candidate (NVFP4 KV, writer f6, reader d1, 4 slots x 163,840 positions including the reply). fp8-4x120k: the conservative alternative (4 x 122,880).";
    };
    promptAttention = lib.mkOption {
      type = lib.types.enum [ "fp8" "f16" ];
      default = "fp8";
      description = "fp8 for the performance canary, f16 as the conservative diagnostic option.";
    };
    ratfire = lib.mkOption {
      type = lib.types.enum [ "off" "spec" "dkv" "dkv4" "pool" ];
      default = "off";
      description = "RATFIRE engine settings (checkpoint reuse, U=3 expert staging, batch speculation 1..7) from the flake module's ratfire options. spec: basalt-ratfire-spec (the 2026-11-30 RATFIRE production engine); dkv: basalt-ratfire-dkv (spec + patch 0042, int8 drafter KV; required by the -dkv/-af6 profiles).";
    };
    conversationCacheMiB = lib.mkOption { type = lib.types.ints.unsigned; default = 0; description = "RAM conversation cache in MiB (parked slots); 0 disables it."; };
    port = lib.mkOption { type = lib.types.port; default = 18081; description = "Loopback port."; };
    modelFile = lib.mkOption {
      type = lib.types.str;
      default = "${config.my.paths.vllmModels}/Inkling-2-Mini-NVFP4-MX8.basalt";
      description = "The converted .basalt pack. It must live outside /home (the unit runs with ProtectHome); copy it from /home/celes/inkling-models once, with the Qwen service untouched.";
    };
    bootEngine = lib.mkOption {
      type = lib.types.enum [ "inkling" "qwen" ];
      default = "inkling";
      description = "The engine that holds the 5090 after boot. The other unit stays installed but is not started; inkling2-engine-switch moves between them. Both never start together (one lease).";
    };
    routing = {
      url = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; description = "OmniRoute base URL for the switch's routing step."; };
      keyFile = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; description = "File with an OmniRoute management key (sops secret path)."; };
      qwenConnections = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "OmniRoute provider connection ids of the Qwen engine."; };
      inklingConnections = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "OmniRoute provider connection ids of the Inkling engine."; };
    };
  };
  config = lib.mkIf cfg.enable {
    services.inkling2-rtx = {
      enable = true;
      # the frozen candidate (patches 0001-0006, 0010-0029, 0201); the default of the flake's module
      package = inputs.inkling2.packages."x86_64-linux".inkling2-candidate;
      modelPath = cfg.modelFile;
      port = cfg.port;
      host = "127.0.0.1";
      user = "vllm";
      group = "vllm";
      gpuLockFile = "/run/arcane-gpu/5090.lock";
      gpuLaunch = ./gpu_launch.py;
      profile = cfg.profile;
      promptAttention = cfg.promptAttention;
      promptQuantum = 4096;
      conversationCacheMiB = cfg.conversationCacheMiB;   # 0 = patch 0026 parking off; the pool profile sets 32768 (docs/ratfire4-02-stampede.md)
      ratfire = lib.mkIf (cfg.ratfire != "off") {
        enable = true;
        enginePackage = inputs.inkling2.packages."x86_64-linux"."basalt-ratfire-${cfg.ratfire}";
      };
      switch = {
        enable = true;
        qwenUnit = "qwen27b.service";
        qwenPort = 8010;
        qwenModel = "qwen3.8-27b-nvfp4";
        omnirouteUrl = cfg.routing.url;
        omnirouteKeyFile = cfg.routing.keyFile;
        qwenConnections = cfg.routing.qwenConnections;
        inklingConnections = cfg.routing.inklingConnections;
      };
    };
    # the boot engine: exactly one of the two units is wanted at boot
    systemd.services.inkling2-rtx.wantedBy = lib.mkForce (lib.optional (cfg.bootEngine == "inkling") "multi-user.target");
    systemd.services.qwen27b.wantedBy = lib.mkIf (cfg.bootEngine == "inkling") (lib.mkForce [ ]);
    # OmniRoute (remote, over WireGuard) reaches the engine the way it reaches Qwen's nginx: a socat on the tunnel IP.
    # Harmless while the unit is stopped (connection refused); the engine itself stays on loopback.
    systemd.services.omniroute-inkling-proxy = {
      description = "Expose the Inkling engine (loopback ${toString cfg.port}) only through the OmniRoute WireGuard tunnel";
      after = [ "wireguard-omniroute.service" ];
      wants = [ "wireguard-omniroute.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.socat}/bin/socat TCP-LISTEN:${toString cfg.port},bind=192.168.133.3,reuseaddr,fork TCP:127.0.0.1:${toString cfg.port}";
        Restart = "always";
        RestartSec = "10s";
      };
    };
  };
}
