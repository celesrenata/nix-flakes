{
  description = "Personal NixOS Configuration - ESXi Baremetal and MacBook T2 Support";

  # Input sources for the flake
  # This section defines all external dependencies and their versions
  inputs = {
    # Core NixOS packages - unstable as main, old stable for compatibility
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";           # Main channel (unstable)
    nixpkgs-24_11.url = "github:nixos/nixpkgs/nixos-24.11";       # Real SDL2 (pre sdl2-compat)

    # Home Manager for user environment management
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";  # Use same nixpkgs version

    # Hyte Y70 Touch-Infinite Display
    hyte-touch-infinite-flakes.url = "github:celesrenata/hyte-touch-infinite-flakes";
    hyte-touch-infinite-flakes.inputs.nixpkgs.follows = "nixpkgs";

    # Application launchers and desktop utilities
    anyrun.url = "github:Kirottu/anyrun";                          # Application launcher
    # anyrun.inputs.nixpkgs.follows = "nixpkgs";                   # Disabled due to compatibility issues

    # Exo acceleration
    #exo.url = "github:celesrenata/exo/main";

    # Kiro CLI
    kiro-cli.url = "github:celesrenata/kiro-cli-flake";
    kiro-cli.inputs.nixpkgs.follows = "nixpkgs";

    # AI and machine learning tools
    # ComfyUI now available in nixpkgs (PR #441841)
    nix-comfyui.url = "github:utensils/nix-comfyui";
    
    # OneTrainer for diffusion model training
    onetrainer-flake.url = "github:celesrenata/OneTrainer-flake/dev";
    onetrainer-flake.inputs.nixpkgs.follows = "nixpkgs";

    # Native C++/CUDA inference engine (libq27.so) for Qwen3.8-27B on an
    # RTX 5090 -- the bespoke SM120 engine that replaces vLLM as the 5090
    # coder. Builds the engine + the runtime Python env + the frontend files;
    # installed as the `qwen27b` NixOS service via esnixi/qwen3-engine.nix.
    qwen27b.url = "github:celesrenata/qwen3-27b-5090";
    qwen27b.inputs.nixpkgs.follows = "nixpkgs";
    # Basalt (pinned) serving Inkling 2 Mini on the 5090; default-off wrapper in esnixi/inkling2-engine.nix.
    # RATFIRE II (2026-11-30): pinned to the local inkling-2-mini-rtx-5090 checkout, branch ratfire2 (not yet pushed upstream).
    inkling2.url = "git+file:///home/celes/sources/celesrenata/inkling-2-mini-rtx-5090?ref=ratfire5&rev=2fb12330879677334c8cf40989d6719eb0dc7e18";
    inkling2.inputs.nixpkgs.follows = "nixpkgs";

    # Window managers and desktop environments
    hyprland.url = "github:hyprwm/Hyprland";                     # Official Hyprland flake (0.56)
    hyprland.inputs.nixpkgs.follows = "nixpkgs";
    hyprland-plugins.url = "github:hyprwm/hyprland-plugins";     # Official Hyprland plugins (hyprbars, etc.)
    hyprland-plugins.inputs.hyprland.follows = "hyprland";
    niri.url = "github:sodiboo/niri-flake";                       # Niri wayland compositor (experimental)
    dots-hyprland.url = "github:celesrenata/end-4-flakes/upstream-sync-2026";
    dots-hyprland.inputs.nixpkgs.follows = "nixpkgs";
    dots-hyprland-source.url = "github:celesrenata/dots-hyprland/quickshell-locked";
    dots-hyprland-source.flake = false;                           # Source files only, not a flake

    # Mermaid diagram renderer (pure Rust, no Chromium)
    mermaid-rs-renderer.url = "github:1jehuang/mermaid-rs-renderer";
    mermaid-rs-renderer.inputs.nixpkgs.follows = "nixpkgs";

    # Graphics and OpenGL support
    nix-gl-host.url = "github:numtide/nix-gl-host";               # OpenGL support for non-NixOS
    nixgl.url = "github:nix-community/nixGL";                     # OpenGL wrapper

    # Gaming and Steam enhancements
    protontweaks.url = "git+https://codeberg.org/ribbon-studios/protontweaks";       # Steam Proton tweaks

    # Development tools and environments
    dream2nix.url = "github:nix-community/dream2nix";             # Language-specific package management
    nix-vscode-extensions.url = "github:nix-community/nix-vscode-extensions";  # VSCode extensions

    # Desktop shell and widgets (currently using gorsbart fork)
    # ags.url = "github:Aylur/ags/main";                          # Original AGS (disabled)
    ags.url = "github:gorsbart/ags";                              # Fork with additional features

    # Secrets management with SOPS (Secrets OPerationS)
    sops-nix.url = "github:Mic92/sops-nix";                       # Encrypted secrets management
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    # AI coding assistant CLI
    cline-cli.url = "github:celesrenata/clinecli-flakes";          # Cline AI coding assistant CLI
    cline-cli.inputs.nixpkgs.follows = "nixpkgs";

    # Keyboard remapping - Mac-style keybindings

    # Desktop intelligence MCP server (Hyprland + Quickshell + system tools)
    ii-desktop-mcp.url = "github:celesrenata/hyprmcp/ii-desktop-mcp";
    ii-desktop-mcp.inputs.nixpkgs.follows = "nixpkgs";

    # Menagerie (Zoo Code) VS Code extension — built from source, HM/NixOS/darwin modules
    menagerie.url = "github:celesrenata/menagerie";
    menagerie.inputs.nixpkgs.follows = "nixpkgs";
  };

  # Flake outputs - defines the actual configurations and development environments
  outputs = inputs@{ nixpkgs, anyrun, home-manager, dream2nix, niri, nixgl, nix-gl-host, protontweaks, nix-vscode-extensions, dots-hyprland, dots-hyprland-source, sops-nix, hyte-touch-infinite-flakes, nix-comfyui, onetrainer-flake, qwen27b, cline-cli, kiro-cli, ii-desktop-mcp, menagerie, hyprland, hyprland-plugins, ... }:
  let
    lib = nixpkgs.lib;

    # ── Overlay Groups ─────────────────────────────────────────────────
    overlayGroups = import ./overlays/default.nix { inherit inputs; };

    # ── mkPkgs: Package Set Factory ────────────────────────────────────
    # Creates a fully instantiated nixpkgs package set given a system,
    # backend selector, list of overlay group names, and optional extra overlays.
    mkPkgs = { system, backend, groups, extraOverlays ? [] }:
      import inputs.nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          nvidia.acceptLicense = true;
          cudaSupport = (backend == "cuda");
          rocmSupport = (backend == "rocm");
          permittedInsecurePackages = [
            #"python-2.7.18.7"
            "pypy2.7-setuptools-44.0.0"  # CVE-2025-47273; transitive dep via nix → nix-functional-tests → mercurial
            "pypy2.7-pip-20.3.4"         # CVE-2021-28363; same chain
            "qtwebengine-5.15.19"
            "mbedtls-2.28.10"
            "nodejs-20.20.2"
            "nodejs-slim-20.20.2"
            "tmate-unstable-2022-08-07"
          ];
        };
        overlays = builtins.concatLists (map (g: overlayGroups.${g}) groups) ++ extraOverlays;
      };

    # ── mkHost: Host Configuration Factory ─────────────────────────────
    # Creates a complete nixpkgs.lib.nixosSystem configuration for a host.
    mkHost = { hostname, system, backend, groups, extraModules ? [], homeImports ? [], extraOverlays ? [] }:
      let
        # Base package set: overlays selected based on host profile groups
        pkgsBase = mkPkgs {
          inherit system extraOverlays;
          backend = "cpu";
          groups = [ "common" "desktop" "development" ]
            ++ lib.optionals (groups.games or false) [ "gaming" ];
        };

        # Accelerator package set: backend-selected, common + ai overlays (only when AI is enabled)
        pkgsAccel = mkPkgs {
          inherit system;
          inherit backend;
          groups = [ "common" ] ++ lib.optionals (groups.ai or false) [ "ai" ];
        };

      in
      inputs.nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs pkgsAccel;
        } // lib.optionalAttrs (inputs.hyte-touch-infinite-flakes.inputs.quickshell.packages ? ${system}) {
          quickshell = inputs.hyte-touch-infinite-flakes.inputs.quickshell.packages.${system}.default;
        };

        modules = [
          # Set nixpkgs to use our pre-configured base package set
          { nixpkgs.pkgs = pkgsBase; }

          # Core system configuration
          ./configuration.nix

          # Profile option declarations
          ./modules/profiles/options.nix

          # Profile modules
          ./modules/profiles/ai.nix
          ./modules/profiles/development.nix
          ./modules/profiles/video-editing.nix

          # Host-specific extra modules
        ] ++ extraModules ++ [

          # Set profile options and acceleration backend from host matrix
          {
            my.profiles.games.enable = groups.games or false;
            my.profiles.development.enable = groups.development or false;
            my.profiles.videoEditing.enable = groups.videoEditing or false;
            my.profiles.virtualization.enable = groups.virtualization or false;
            my.profiles.ai.enable = groups.ai or false;
            my.profiles.miniAi.enable = groups.miniAi or false;
            my.acceleration.backend = backend;
          }

          # Home Manager integration for user environment
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "hm-bak";
            home-manager.backupCommand = "rm -f $1.hm-bak; mv $1 $1.hm-bak";
            home-manager.verbose = true;

            home-manager.extraSpecialArgs = {
              inherit inputs;
            };

            home-manager.users.celes = {
              imports = homeImports;
            };
          }
        ];
      };

    # ── Host Matrix ────────────────────────────────────────────────────
    # Declarative mapping of hostnames to backends, profiles, and modules.
    hosts = {
      esnixi = {
        system = "x86_64-linux";
        backend = "cuda";
        groups = {
          games = true;
          development = true;
          videoEditing = true;
          virtualization = true;
          ai = true;
        };
        extraModules = [
          # Platform-specific esnixi configurations
          ./esnixi/hardware-configuration.nix
          ./esnixi/boot.nix
          ./esnixi/games.nix
          ./esnixi/graphics.nix
          ./esnixi/hyte-touch.nix
          ./esnixi/monitoring.nix
          ./esnixi/networking.nix
          ./esnixi/remote-desktop.nix
          ./esnixi/thunderbolt.nix
          ./esnixi/virtualisation.nix
          ./esnixi/lvra.nix
          ./esnixi/vllm-proxy.nix
          ./esnixi/lan-mouse.nix
          ./esnixi/omniroute-wireguard.nix
          ./esnixi/clipboard-sync.nix
          ./esnixi/qdrant.nix
          ./esnixi/backup.nix
          #./esnixi/exo.nix                            # Disabled: requires exo flake input
          #./esnixi/dcgm-exporter.nix                  # Disabled: dcgm-exporter not in nixpkgs

          # Shared configuration modules
          ./remote-build.nix
          ./secrets.nix

          # CA certificate configuration
          {
            security.pki.certificates = [
              (builtins.readFile ./celestium-ca.crt)
            ];
          }

          # External modules
          hyte-touch-infinite-flakes.nixosModules.hyte-touch
          protontweaks.nixosModules.protontweaks
          sops-nix.nixosModules.sops
        ];
        homeImports = [
          ./home/default.nix
          ./home/programs/comfyui.nix
          ./home/programs/lvra.nix
          ./home/programs/ii-desktop-mcp.nix
          ./esnixi/hyprland.nix
          ii-desktop-mcp.homeManagerModules.default
          menagerie.homeManagerModules.default
        ];
      };

      # ── Nigel (Ryzen AM5 desktop) ───────────────────────────────────
      # CPU: AMD Ryzen (AM5, Zen 4/5)   GPU: modern NVIDIA (Turing+ / Ada)
      # Storage: NVMe (auto-tiered by nigel/setup.sh — fastest drive gets
      #          /nix + build scratch, slower drives get /home + bulk)
      #
      # Per-component triggers (flip true/false, same mechanism as esnixi):
      #   games          — Steam, Proton, gamemode, xpadneo
      #   development    — compilers, language runtimes, AWS, nix tooling
      #   videoEditing   — kdenlive, ffmpeg, blender
      #   virtualization — Docker, QEMU/KVM, Windows VM (AMD IOMMU passthrough)
      #   miniAi         — Ollama on CUDA only (no vLLM/TensorRT/Open WebUI)
      nigel = {
        system = "x86_64-linux";
        backend = "cuda";  # Real NVIDIA GPU — CUDA-accelerated ollama
        groups = {
          games = true;
          development = true;
          videoEditing = false;
          virtualization = true;
          ai = false;      # full AI stack (vLLM/TensorRT/Open WebUI) stays off
          miniAi = true;   # lightweight CUDA ollama only (nigel/mini-ai.nix)
        };
        # mini-ai keeps inference lean: it uses the CUDA-built upstream ollama
        # from pkgsAccel (backend=cuda) without pulling the heavy "ai" overlay
        # group (custom ollama build, vLLM, TensorRT, bitsandbytes, xformers).
        extraModules = [
          # Platform-specific Nigel configurations
          ./nigel/hardware-configuration.nix
          ./nigel/boot.nix
          ./nigel/games.nix
          ./nigel/graphics.nix
          ./nigel/networking.nix
          ./nigel/virtualisation.nix
          ./nigel/development.nix
          ./nigel/mini-ai.nix

          # Shared configuration modules
          ./remote-build.nix
          ./secrets.nix

          # CA certificate configuration
          {
            security.pki.certificates = [
              (builtins.readFile ./celestium-ca.crt)
            ];
          }

          # External modules
          protontweaks.nixosModules.protontweaks
          sops-nix.nixosModules.sops
        ];
        homeImports = [
          ./home/default.nix
          ./home/programs/development.nix
          ./home/programs/media.nix
          ./home/programs/productivity.nix
          ./nigel/hyprland.nix
        ];
      };

      # ── VirtualBox/VMware VM (x86_64) ─────────────────────────────────
      nixbox = {
        system = "x86_64-linux";
        backend = "cpu";
        groups = {
          games = true;
          development = true;
          videoEditing = true;
          virtualization = false;
          ai = false;
        };
        extraModules = [
          # Platform-specific VM configurations
          ./vm-x86/hardware-configuration.nix
          ./vm-x86/boot.nix
          ./vm-x86/graphics.nix
          ./vm-x86/networking.nix
          ./vm-x86/virtualisation.nix

          # Shared configuration modules
          ./secrets.nix

          # CA certificate configuration
          {
            security.pki.certificates = [
              (builtins.readFile ./celestium-ca.crt)
            ];
          }

          # External modules
          protontweaks.nixosModules.protontweaks
          sops-nix.nixosModules.sops
        ];
        homeImports = [
          ./home/default.nix
          ./home/programs/ii-desktop-mcp.nix
          ./vm-x86/hyprland.nix
          ii-desktop-mcp.homeManagerModules.default
          menagerie.homeManagerModules.default
        ];
      };

      # ── Parallels Desktop VM (Apple Silicon / aarch64) ───────────────
      nixberry = {
        system = "aarch64-linux";
        backend = "cpu";
        groups = {
          games = true;
          development = true;
          videoEditing = true;
          virtualization = false;
          ai = false;
        };
        extraModules = [
          # Platform-specific VM configurations
          ./vm/hardware-configuration.nix
          ./vm/boot.nix
          ./vm/graphics.nix
          ./vm/networking.nix
          ./vm/virtualisation.nix

          # Shared configuration modules
          ./secrets.nix

          # CA certificate configuration
          {
            security.pki.certificates = [
              (builtins.readFile ./celestium-ca.crt)
            ];
          }

          # External modules
          protontweaks.nixosModules.protontweaks
          sops-nix.nixosModules.sops
        ];
        homeImports = [
          ./home/default.nix
          ./home/programs/ii-desktop-mcp.nix
          ./vm/hyprland.nix
          ii-desktop-mcp.homeManagerModules.default
          menagerie.homeManagerModules.default
        ];
      };
    };

  in {
    # Development environments for various projects
    devShells.x86_64-linux.default =
      let
        pkgs-devshell = import inputs.nixpkgs {
          system = "x86_64-linux";
          config = {
            cudaSupport = true;
            allowUnfree = true;
            allowBroken = true;
          };
        };
      in
      pkgs-devshell.mkShell {
        name = "helmfile devShell";
        nativeBuildInputs = with pkgs-devshell; [
          bashInteractive
        ];
        buildInputs = with pkgs-devshell; [
          kubernetes-helm-wrapped
          helmfile-wrapped
        ];
      };

    # NixOS system configurations generated from host matrix
    nixosConfigurations = (builtins.mapAttrs (name: cfg: mkHost (cfg // { hostname = name; })) hosts) // {
      portable = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [ ./installer/portable.nix ];
      };
    };

    # Re-export darwin configuration for M5 Max MacBook Pro from m5max-darwin-flake
    darwinConfigurations.stabulous = inputs.m5max-darwin-flake.darwinConfigurations.stabulous;
  };
}
