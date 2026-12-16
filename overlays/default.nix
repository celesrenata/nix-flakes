# Overlay Group Registry
# Exports named groups of overlay functions so that mkPkgs can select
# which overlays to apply to each package set.
#
# Usage:
#   overlayGroups = import ./overlays/default.nix { inherit inputs; };
#   overlayGroups.common ++ overlayGroups.desktop  # => list of overlay functions

{ inputs }:

{
  # Overlays needed by all hosts: OpenGL, Hyprland desktop base, keyboard visualizer, debugpy
  common = [
    (import ./inline-snapshot-fix.nix)
    inputs.hyprland.overlays.hyprland-packages
    inputs.hyprland.overlays.hyprland-extras
    (import ./xdph-libstdcxx-fix.nix)
    (import ./ii-desktop-mcp.nix inputs)
    inputs.nixgl.overlay
    inputs.dots-hyprland.overlays.default
    (import ./keyboard-visualizer.nix)
    (import ./debugpy.nix)
    (import ./comfyui.nix)
    (import ./mkvtoolnix.nix)
    (import ./tidal-hifi.nix)
    (import ./perplexity-desktop.nix)
    (import ./ltrace-skip-tests.nix)
    (import ./dcgm-skip-flaky-tests.nix)
    (import ./sentence-transformers-skip-lstm-test.nix)
    (import ./lan-mouse-libgit2.nix)
    (import ./hyprpaper-protocol-fix.nix)
    (import ./hyprlock-hyprgraphics-fix.nix)
    (import ./discord-build-info-fix.nix)
  ];

  # Desktop environment overlays: theming, emoji picker, calculator, DP-3 filter
  desktop = [
    (import ./materialyoucolor.nix)
    (import ./end-4-dots.nix)
    (import ./fuzzel-emoji.nix)
    (import ./wofi-calc.nix)
    (import ./dots-hyprland-dp3-filter.nix inputs)
  ];

  # Development tool overlays: Helm, JetBrains, LaTeX, static Nix, MCP servers
  development = [
    (import ./helmfile.nix)
    (import ./jetbrains-toolbox.nix)
    (import ./latex.nix)
    (import ./nix-static.nix)
    (import ./mcp-servers.nix)
    (import ./codex-aws-lc.nix)
  ];

  # Gaming overlays: Proton tweaks, VR, real SDL2
  gaming = [
    inputs.protontweaks.overlay
    (import ./wivrn-fix.nix)
    (import ./sdl2-real.nix { inherit inputs; })
    (import ./alvr-zstd.nix)
  ];

  # AI/ML overlays: CUDA 13.5 pin, TensorRT, Ollama, xformers binary, distcc.
  # (The source-built vLLM stack -- overlays/vllm.nix with its torch 2.13
  # override -- was removed; the native qwen27b engine is the 5090 coder.)
  ai = [
    # Use CUDA 13 for Blackwell SM120 native support.
    #
    # cuda_compat is a driver forward-compat shim. In this nixpkgs pin the
    # CUDA 13.2 redist manifest lists a linux-x86_64 cuda_compat tarball, but
    # the derivation is mis-gated (meta.platforms = []) and its src is unwired,
    # so it fails to build ("variable $src should point to the source") and
    # poisons the entire 13.2 closure (cuda_cudart propagates it). cuda_compat
    # only matters for running newer-CUDA binaries against an OLDER driver;
    # esnixi runs a current NVIDIA 580 driver, so it is unnecessary here.
    # Replace it with an empty output that satisfies the cuda-compat runpath
    # hook without a source, keeping the intended CUDA 13 stack buildable.
    (final: prev:
      {
        # Pin to cudaPackages_13_5 explicitly rather than the floating
        # cudaPackages_13 alias. nixpkgs' cuda-bindings python module only knows
        # a fixed set of CUDA versions and throws "Unsupported cuda-bindings
        # version" for unknown ones, so an explicit pin keeps the whole AI accel
        # stack on one consistent, buildable CUDA closure across channel bumps.
        cudaPackages = prev.cudaPackages_13_5.overrideScope (cudaFinal: cudaPrev: {
          cuda_compat = prev.runCommand "cuda_compat-stub-595.58.03" {
            meta = (cudaPrev.cuda_compat.meta or {}) // {
              platforms = [ "x86_64-linux" ];
              broken = false;
            };
          } ''
            mkdir -p "$out/lib"
          '';

          # NCCL 2.32.7-1: correct a stale source hash. nixpkgs pins the
          # NVIDIA/nccl v2.32.7-1 tag tarball (after its .git_archival.txt
          # postFetch normalisation) at
          # sha256-MlUF8m2yBTGcfq0t6Fd5W3rpsmQNC38EXctdfY/eVYs=, but GitHub now
          # serves a different archive for that tag, so the fixed-output fetch
          # fails with a hash mismatch. Verified the current hash independently:
          # `nix store prefetch-file --unpack` of
          # https://github.com/NVIDIA/nccl/archive/refs/tags/v2.32.7-1.tar.gz,
          # apply the same sed as nixpkgs' postFetch, `nix hash path`
          # -> sha256-KOZdtcINYsXe25MW22hYAVpSZ22OXI8qTeEddUTCrZ0= (matches the
          # "got" value from the failing build). Remove once nixpkgs updates the pin.
          nccl = cudaPrev.nccl.overrideAttrs (old: {
            src = old.src.overrideAttrs (_: {
              outputHash = "sha256-KOZdtcINYsXe25MW22hYAVpSZ22OXI8qTeEddUTCrZ0=";
            });
          });
        });
      })
    (import ./tensorrt.nix)
    (import ./torch-no-nvshmem.nix)
    (import ./ollama.nix)
    (import ./xformers-bin-0_0_28_post3.nix)
    (import ./distcc-builds.nix)
  ];
}
