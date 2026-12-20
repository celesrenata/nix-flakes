# Development tools and programming environment
{ inputs, lib, pkgs, config, ... }:

{
  # VSCode configuration
  programs.vscode = {
    enable = true;
    package = pkgs.vscode;
    profiles.default.extensions = with pkgs.vscode-extensions; [
      oderwat.indent-rainbow
      eamodio.gitlens
      jnoortheen.nix-ide
    ];
  };

  # Git configuration
  programs.git = {
    enable = true;
    lfs.enable = true;
    # Gitea (git.celestium.life) credential helper: reads the sops-nix
    # `gitea_token` secret (materialised at /run/secrets/gitea_token) via the
    # helper script, so `git push` over HTTPS never prompts for a
    # username/password. Host-scoped (credential.<url>.helper) so it only
    # applies to git.celestium.life and leaves the global AWS CodeCommit
    # helper untouched for other hosts.
    settings = {
      credential."https://git.celestium.life".helper =
        "!${config.home.homeDirectory}/.local/bin/git-credential-gitea-sops";
    };
  };

  # Development packages
  home.packages = with pkgs; [
    # Development Tools
    jetbrains-toolbox
    git
    git-lfs
    nodejs_22
    meson
    # gcc13                                 # Temporarily disabled due to collision with clang
    cmake
    pkg-config
    glib.dev
    glib
    glibc.dev
    gobject-introspection.dev
    openjdk
    pango.dev
    harfbuzz.dev
    cairo.dev
    gdk-pixbuf.dev
    atk.dev
    libpulseaudio.dev
    typescript
    ninja
    nil

    # AWS Tools
    aws-cdk-cli
    awscli2

    # MicroTex Dependencies
    tinyxml-2
    gtkmm3
    gtksourceviewmm
    cairomm_1_16
    gnumake

    # Other development tools
    graphviz
    inputs.mermaid-rs-renderer.packages.${pkgs.stdenv.hostPlatform.system}.default  # mmdr - fast mermaid renderer

    # Python environment with development packages
    pyenv.out
    (pkgs.lib.setPrio 10 (pkgs.python3.withPackages(ps: with ps; [
      # Input handling and system integration
      evdev
      xkeysnail
      pydbus
      dbus-python
      watchdog
      
      # Data analysis and visualization
      pandas
      matplotlib
      
      # GUI and desktop integration
      gtk3
      pygobject3
      
      # Package management and build tools
      poetry-core
      pip
      setuptools-scm
      wheel
      hatchling
      pytest
      
      # Utilities
      pywal
      pyyaml
      appdirs
      inotify-simple
      ordered-set
      six
      pycairo
    ])))
  ] ++ (with pkgs; [
    # Unstable development packages
    fastfetch
    vesktop
  ]);
}
