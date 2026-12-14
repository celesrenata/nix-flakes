{ ... }:
{
  # The 5090 runs one engine: FOXFIRE (Qwen4-35B-A3B, esnixi/foxfire.nix). The previous engines, their modules, flake
  # inputs and weights were removed on 2026-12-14. Rollback: NixOS generation 495 or earlier (git history has the modules).
  imports = [ ./comfy-worker.nix ./vllm-idle.nix ./foxfire.nix ];
  my.foxfire.enable = true;   # FOXFIRE primary endpoint + gpuq (esnixi/foxfire.nix)
  my.foxfire.legacyAliases = [ "inkling-2-mini" ];   # TRANSITIONAL: until the cluster OmniRoute stops sending inkling-2-mini; then remove this line
}
