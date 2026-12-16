# Fix hyprpaper 0.8.5 build against hyprwire master.
#
# Problem: the Hyprland flake input's overlay replaces nixpkgs' hyprwire with
# hyprwire master, whose scanner now rejects enum args that reference unknown
# enums ("scanner: reject enum args referencing unknown enums"). hyprpaper
# 0.8.5's hw-protocols/hyprpaper_core.xml references the nonexistent enum
# "hyprpaper_wallpaper_application_error" (the real one is "applying_error"),
# so protocol generation fails:
#   hyprpaper_wallpaper.failed: arg "error" references unknown enum
#   "hyprpaper_wallpaper_application_error"
#
# Fix: apply upstream hyprpaper commit 69d868c ("hw-protocols/core: fix bad
# interface name"). Remove this overlay once a hyprpaper release > 0.8.5 that
# includes it lands in nixpkgs.

final: prev:

{
  hyprpaper = prev.hyprpaper.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      (prev.fetchpatch {
        name = "hyprpaper-fix-bad-interface-name.patch";
        url = "https://github.com/hyprwm/hyprpaper/commit/69d868cdbeb0b370604d70acb05aeac2fdc680ed.patch";
        hash = "sha256-3TGIfmCsZWa9N5Uj7gTped2Fo6UPbgit6dk8UNpu+3M=";
      })
    ];
  });
}
