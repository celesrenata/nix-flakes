# Fix hyprlock 0.9.7 build against hyprgraphics master.
#
# Problem: the Hyprland flake input's overlay replaces nixpkgs' hyprgraphics
# with hyprgraphics master (0.7.0+date=2026-12-03). hyprlock 0.9.7 has
# `using namespace Hyprgraphics` in src/defines.hpp, and master now exports
# Hyprgraphics::CImage, which clashes with hyprlock's own CImage widget:
#   src/renderer/widgets/Image.cpp: error: reference to 'CImage' is ambiguous
#
# Fix: apply upstream hyprlock commit 5a8cc09 ("defines: remove using namespace
# Hyprgraphcs", 2026-12-04). Its flake.lock hunk is excluded (not used by the
# nixpkgs build). Remove this overlay once a hyprlock release > 0.9.7 that
# includes it lands in nixpkgs.

final: prev:

{
  hyprlock = prev.hyprlock.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      (prev.fetchpatch {
        name = "hyprlock-remove-using-namespace-hyprgraphics.patch";
        url = "https://github.com/hyprwm/hyprlock/commit/5a8cc099d6aad78e2e02cfec25487bb4a5524ab0.patch";
        excludes = [ "flake.lock" ];
        hash = "sha256-b8fm8sy6BbsDVKN4Wj+0koVS3et2J4e/UqMw8XKoPR8=";
      })
    ];
  });
}
