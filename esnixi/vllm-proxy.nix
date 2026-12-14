{ ... }:
{
  # The 5090 runs one engine: FOXFIRE (Qwen4-35B-A3B, esnixi/foxfire.nix). The Inkling engine (esnixi/inkling2-engine.nix)
  # and the Qwen 3.8 native engine (esnixi/qwen3-engine.nix, nginx 2701 -> 8010) were removed on 2026-12-14; their module
  # files and flake inputs are left in the tree, unimported. Rollback: the NixOS generations before 496, or re-add the imports.
  imports = [ ./comfy-worker.nix ./vllm-idle.nix ./foxfire.nix ];
  my.foxfire.enable = true;   # FOXFIRE primary endpoint + gpuq (esnixi/foxfire.nix)
  my.foxfire.legacyAliases = [ "inkling-2-mini" ];   # TRANSITIONAL: until the cluster OmniRoute stops sending inkling-2-mini; then remove this line
}
