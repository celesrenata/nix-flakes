# Fix Discord 1.0.171 failing to start:
#   fatal: Error: Cannot find module 'discord_desktop_core'
#
# Problem: the 1.0.171 host ("new updater") no longer honours settings.json
# SKIP_*_UPDATE plus the <config>/<version>/modules symlink that nixpkgs'
# wrapper sets up. It reads its module location from resources/build_info.json
# (`localModulesRoot`, `disableUpdater`) and otherwise falls back to the empty
# ~/.config/discord/module_data, so none of the bundled modules are found.
#
# Fix: backport the postInstall step of nixpkgs 6199c76f8 ("discord: Fix updater
# patch to align with the new updater", 2026-12-02), which writes both keys into
# build_info.json. The older wrapper bits that commit removes (settings.json
# patching and the modules symlink) are harmless and left in place.
# Remove this overlay once the pinned nixpkgs contains 6199c76f8.

final: prev:

{
  discord = prev.discord.override {
    unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
}
