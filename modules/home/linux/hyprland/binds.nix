{ config, lib, ... }: let
  hudFlags = lib.optionalString config.frameworkDesktop.enable " -d";
in
{
  wayland.windowManager.hyprland.settings = {
    binds = {
      movefocus_cycles_fullscreen = true;
    };

    bind = [
      "$mainMod, F1, exec, hyprctl binds -j | jq -r '.[] | [.modmask, .key, .dispatcher, .arg] | @tsv' | vicinae dmenu -p Shortcuts"
      "$mainMod, Return, exec, ghostty --gtk-single-instance=true"
      "$mainMod SHIFT, Return, exec, [fullscreen on] ghostty"
      "$mainMod, SPACE, exec, vicinae toggle"
      "$mainMod, D, exec, vicinae toggle"
      "$mainMod, B, exec, firefox"
      "$mainMod SHIFT, D, exec, discord"
      "$mainMod, Q, killactive,"
      "$mainMod, F, fullscreen, 0"
      "$mainMod SHIFT, F, fullscreen, 1"
      "$mainMod, L, exec, hyprlock"
      "$mainMod, Escape, exec, hyprlock"
      "ALT, Escape, exec, hyprlock"
      "$mainMod SHIFT, Escape, exec, wlogout"
      "$mainMod, P, pseudo,"
      "$mainMod, X, layoutmsg, togglesplit"
      "$mainMod, T, togglefloating,"
      "$mainMod, E, exec, nautilus --new-window"
      "ALT, E, exec, nautilus --new-window"
      "$mainMod SHIFT, B, exec, systemctl --user kill -s USR1 waybar.service"
      "$mainMod, C, exec, hyprpicker -a"
      "$mainMod, W, exec, nwg-displays"
      "$mainMod, N, exec, swaync-client -t -sw"
      "CTRL SHIFT, Escape, exec, missioncenter"

      # switch focus
      "$mainMod, left,  movefocus, l"
      "$mainMod, right, movefocus, r"
      "$mainMod, up,    movefocus, u"
      "$mainMod, down,  movefocus, d"
      "$mainMod, h, movefocus, l"
      "$mainMod, j, movefocus, d"
      "$mainMod, k, movefocus, u"

      "$mainMod, left,  alterzorder, top"
      "$mainMod, right, alterzorder, top"
      "$mainMod, up,    alterzorder, top"
      "$mainMod, down,  alterzorder, top"
      "$mainMod, h, alterzorder, top"
      "$mainMod, j, alterzorder, top"
      "$mainMod, k, alterzorder, top"

      "CTRL ALT, up, exec, hyprctl dispatch focuswindow floating"
      "CTRL ALT, down, exec, hyprctl dispatch focuswindow tiled"

      # switch workspace
      "$mainMod, 1, workspace, 1"
      "$mainMod, 2, workspace, 2"
      "$mainMod, 3, workspace, 3"
      "$mainMod, 4, workspace, 4"
      "$mainMod, 5, workspace, 5"
      "$mainMod, 6, workspace, 6"
      "$mainMod, 7, workspace, 7"
      "$mainMod, 8, workspace, 8"
      "$mainMod, 9, workspace, 9"

      # Send silently. Shift+3/4/5 are reserved for capture.
      "$mainMod SHIFT, 1, movetoworkspacesilent, 1" # movetoworkspacesilent
      "$mainMod SHIFT, 2, movetoworkspacesilent, 2"
      "$mainMod CTRL SHIFT, 3, movetoworkspacesilent, 3"
      "$mainMod CTRL SHIFT, 4, movetoworkspacesilent, 4"
      "$mainMod CTRL SHIFT, 5, movetoworkspacesilent, 5"
      "$mainMod SHIFT, 6, movetoworkspacesilent, 6"
      "$mainMod SHIFT, 7, movetoworkspacesilent, 7"
      "$mainMod SHIFT, 8, movetoworkspacesilent, 8"
      "$mainMod SHIFT, 9, movetoworkspacesilent, 9"
      "$mainMod CTRL, c, movetoworkspace, empty"

      # window control
      "$mainMod SHIFT, left, movewindow, l"
      "$mainMod SHIFT, right, movewindow, r"
      "$mainMod SHIFT, up, movewindow, u"
      "$mainMod SHIFT, down, movewindow, d"
      "$mainMod SHIFT, h, movewindow, l"
      "$mainMod SHIFT, j, movewindow, d"
      "$mainMod SHIFT, k, movewindow, u"
      "$mainMod SHIFT, l, movewindow, r"

      "$mainMod CTRL, left, resizeactive, -80 0"
      "$mainMod CTRL, right, resizeactive, 80 0"
      "$mainMod CTRL, up, resizeactive, 0 -80"
      "$mainMod CTRL, down, resizeactive, 0 80"
      "$mainMod CTRL, h, resizeactive, -80 0"
      "$mainMod CTRL, j, resizeactive, 0 80"
      "$mainMod CTRL, k, resizeactive, 0 -80"
      "$mainMod CTRL, l, resizeactive, 80 0"

      "$mainMod ALT, left, moveactive,  -80 0"
      "$mainMod ALT, right, moveactive, 80 0"
      "$mainMod ALT, up, moveactive, 0 -80"
      "$mainMod ALT, down, moveactive, 0 80"
      "$mainMod ALT, h, moveactive,  -80 0"
      "$mainMod ALT, j, moveactive, 0 80"
      "$mainMod ALT, k, moveactive, 0 -80"
      "$mainMod ALT, l, moveactive, 80 0"

      # media and volume controls
      ", XF86AudioMute, exec, volumectl${hudFlags} toggle-mute"
      ", XF86AudioMicMute, exec, volumectl${hudFlags} -m toggle-mute"
      ",XF86AudioPlay,exec, playerctl play-pause"
      ",XF86AudioNext,exec, playerctl next"
      ",XF86AudioPrev,exec, playerctl previous"
      ",XF86AudioStop,exec, playerctl stop"

      "$mainMod, mouse_down, workspace, e-1"
      "$mainMod, mouse_up, workspace, e+1"

      # clipboard manager
      "$mainMod, V, exec, vicinae deeplink vicinae://launch/clipboard/history"
    ] ++ lib.optionals (!config.aerospace.enable) [
      "$mainMod, 0, workspace, 10"
      "$mainMod SHIFT, 0, movetoworkspacesilent, 10"
      "ALT, Return, exec, [float on; size 1111 700] ghostty"
    ];

    bindel = [
      ", XF86AudioRaiseVolume, exec, volumectl${hudFlags} up"
      ", XF86AudioLowerVolume, exec, volumectl${hudFlags} down"
    ] ++ lib.optionals config.frameworkDesktop.enable [
      ", XF86MonBrightnessUp, exec, lightctl${hudFlags} up"
      ", XF86MonBrightnessDown, exec, lightctl${hudFlags} down"
      ", XF86KbdBrightnessUp, exec, lightctl${hudFlags} -D framework_laptop::kbd_backlight up 20%"
      ", XF86KbdBrightnessDown, exec, lightctl${hudFlags} -D framework_laptop::kbd_backlight down 20%"
      "$mainMod, F7, exec, lightctl${hudFlags} -D framework_laptop::kbd_backlight down 20%"
      "$mainMod, F8, exec, lightctl${hudFlags} -D framework_laptop::kbd_backlight up 20%"
    ];

    # mouse binding
    bindm = [
      "$mainMod, mouse:272, movewindow"
      "$mainMod, mouse:273, resizewindow"
    ];
  };
}