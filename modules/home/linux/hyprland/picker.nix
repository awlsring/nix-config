# Keep the password prompt and account picker in sync with Waybar's panels.
{pkgs, lib}: let
  theme = pkgs.writeText "waybar-fuzzel.ini" ''
    [main]
    font=Inter:size=11
    anchor=top-right
    keyboard-focus=on-demand
    exit-on-keyboard-focus-loss=yes
    x-margin=12
    y-margin=10
    width=42
    lines=10
    minimal-lines=yes
    line-height=38
    horizontal-pad=18
    vertical-pad=16
    inner-pad=10
    [colors]
    background=191c29ff
    text=e8ecfbff
    input=e8ecfbff
    prompt=a5c3ffff
    match=99deceff
    selection=2b3854ff
    selection-text=e8ecfbff
    selection-match=99deceff
    border=393e54ff
    [border]
    width=1
    radius=18
    selection-radius=9
  '';
in "${lib.getExe pkgs.fuzzel} --config=${theme}"
