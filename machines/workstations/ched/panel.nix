{pkgs}: let
  design = import ./design.nix {inherit (pkgs) lib;};
  style = pkgs.writeText "panel.css" (design.css (builtins.readFile ./panel.css));
  python = pkgs.python3.withPackages (ps: [
    ps.pygobject3 ps.pulsectl ps.psutil ps.inotify-simple ps.icalendar ps.recurring-ical-events
  ]);
  tools = with pkgs; [
    (import ../../../pkgs/librepods.nix {inherit pkgs;})
    overskride tailscale brightnessctl systemd coreutils playerctl pipewire
    nwg-displays mission-center gnome-calendar curl psmisc
  ];
in pkgs.stdenvNoCC.mkDerivation {
  name = "waybar-panel";
  meta.mainProgram = "waybar-panel";
  dontUnpack = true;
  nativeBuildInputs = with pkgs; [gobject-introspection wrapGAppsHook3];
  buildInputs = with pkgs; [gtk3 gtk-layer-shell networkmanager];
  installPhase = ''
    mkdir -p "$out/bin" "$out/share/panels"
    cp ${./panel.py} "$out/share/panels/panel.py"
    cp ${./activity.py} "$out/share/panels/activity.py"
    makeWrapper ${python}/bin/python3 "$out/bin/ched-activity" \
      --add-flags "$out/share/panels/activity.py" --add-flags ${style} \
      --add-flags ${toString design.motion}
    cp ${./desktop.py} "$out/share/panels/desktop.py"
    cp ${./status.py} "$out/share/panels/status.py"
    makeWrapper ${python}/bin/python3 "$out/bin/waybar-panel" \
      --add-flags "$out/share/panels/desktop.py" --add-flags ${style} \
      --prefix PATH : "${pkgs.lib.makeBinPath tools}"
    makeWrapper ${python}/bin/python3 "$out/bin/panel-status" \
      --add-flags "$out/share/panels/status.py" \
      --prefix PATH : "${pkgs.lib.makeBinPath tools}"
  '';
}
