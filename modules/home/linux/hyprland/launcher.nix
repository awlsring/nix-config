{pkgs, ...}: let
  python = pkgs.python3.withPackages (ps: [ps.pygobject3]);
  overview = pkgs.stdenvNoCC.mkDerivation {
    name = "workspace-overview";
    dontUnpack = true;
    nativeBuildInputs = with pkgs; [gobject-introspection wrapGAppsHook3];
    buildInputs = with pkgs; [gtk3 gtk-layer-shell];
    installPhase = ''
      mkdir -p "$out/bin"
      makeWrapper ${python}/bin/python3 "$out/bin/workspace-overview" \
        --add-flags ${./overview.py}
    '';
  };
in {
  programs.vicinae = {
    enable = true;
    systemd.enable = true;
  };
  home.packages = [overview];
  wayland.windowManager.hyprland.settings.bind = [
    "$mainMod, Tab, exec, vicinae deeplink vicinae://launch/wm/switch-windows"
    "$mainMod, A, exec, workspace-overview"
  ];
}
