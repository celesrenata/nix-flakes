# Override ii-desktop-mcp to use our patched Hyprland
#
# Problem 1: The ii-desktop-mcp flake evaluates its package using
# nixpkgs.legacyPackages (without overlays), which pulls in the
# broken unpatched Hyprland.
#
# Fix: Re-build ii-desktop-mcp with our overlay-patched pkgs.
# This overlay can be removed once the Hyprland/glaze issue is fixed upstream.
#
# Problem 2: ii-desktop-mcp (hyprmcp d2b9ef1+) is written against the mcp 2.x
# SDK (`from mcp.server import MCPServer`). nixpkgs ships mcp 2.3.0
# (github:modelcontextprotocol/python-sdk v2.3.0), but overlays/mcp-servers.nix
# deliberately pins the *system-wide* python `mcp` to 1.30.0 via
# pythonPackagesExtensions so the fastmcp stack (which requires mcp<2.0) keeps
# building. With `pkgs = final` the 1.x pin leaked in and ii-desktop-mcp's
# installCheck failed with "cannot import name 'MCPServer' from 'mcp.server'".
#
# Fix: evaluate ii-desktop-mcp against `final` with pythonPackagesExtensions
# cleared, so its python set sees nixpkgs' native mcp 2.3.0 while everything
# else (Hyprland, other overlays' non-python packages) stays identical.
# The global 1.x pin for fastmcp consumers is untouched.

inputs:

final: prev:

let
  pkgsNativeMcp = final.extend (_: _: { pythonPackagesExtensions = [ ]; });
in
{
  ii-desktop-mcp = import "${inputs.ii-desktop-mcp}/nix/package.nix" {
    pkgs = pkgsNativeMcp;
    src = inputs.ii-desktop-mcp;
  };
}
