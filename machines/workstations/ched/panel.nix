{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.pygobject3 ps.pulsectl]);
in pkgs.stdenvNoCC.mkDerivation {
  name = "waybar-panel";
  meta.mainProgram = "waybar-panel";
  dontUnpack = true;
  nativeBuildInputs = with pkgs; [gobject-introspection wrapGAppsHook3];
  buildInputs = with pkgs; [gtk3 gtk-layer-shell networkmanager];
  installPhase = ''
    mkdir -p "$out/bin"
    makeWrapper ${python}/bin/python3 "$out/bin/waybar-panel" \
      --add-flags ${./panel.py} --add-flags ${./panel.css} \
      --prefix PATH : "${pkgs.overskride}/bin:${pkgs.tailscale}/bin"
  '';
}
