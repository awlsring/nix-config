{lib}: let
  tokens = {
    font = "Inter";
    icons = "Symbols Nerd Font Mono";
    base = "141724";
    surface = "191c29";
    raised = "242939";
    hover = "30374c";
    line = "393e54";
    text = "e8ecfb";
    muted = "abb4cd";
    blue = "a5c3ff";
    mint = "99dece";
    coral = "ffb4a5";
    amber = "f9b780";
    radius = 20;
    smallRadius = 12;
    gap = 8;
    shadow = 24;
    motion = 160;
    barHeight = 36;
  };
  names = builtins.attrNames tokens;
  rgb = hex: lib.concatMapStringsSep ", " (i: toString (lib.fromHexString (builtins.substring i 2 hex))) [0 2 4];
in
  tokens
  // {
    inherit rgb;
    css = builtins.replaceStrings (map (n: "@${n}@") names) (map (n: toString tokens.${n}) names);
  }
