{pkgs, ...}: let
  capture = pkgs.writeShellApplication {
    name = "desktop-capture";
    runtimeInputs = with pkgs; [coreutils grimblast swappy wl-clipboard slurp wf-recorder vicinae systemd libnotify];
    text = ''
      pictures="$HOME/Pictures/Screenshots"
      videos="$HOME/Videos"
      mkdir -p "$pictures" "$videos"
      stamp=$(date +%Y-%m-%d-%H%M%S)
      shot="$pictures/$stamp.png"
      action=''${1:-menu}
      if [[ $action == menu ]]; then
        if systemctl --user is-active --quiet desktop-recording.service; then
          action=Stop
        else
          action=$(printf '%s\n' Screen Region Annotate Record | vicinae dmenu -p "Capture or record a region")
          sleep 0.25
        fi
      fi
      case "$action" in
        Screen) grimblast --notify copysave output "$shot" ;;
        Region) grimblast --notify copysave area "$shot" ;;
        Copy) grimblast copy area ;;
        Annotate) grimblast save area - | swappy -f - ;;
        Record)
          geometry=$(slurp)
          systemd-run --user --collect --unit=desktop-recording \
            --property=KillSignal=SIGINT --property=TimeoutStopSec=15 \
            "$(command -v wf-recorder)" -g "$geometry" -f "$videos/$stamp.mp4"
          notify-send "Recording region" "Press Super+Shift+5 to stop"
          ;;
        Stop)
          systemctl --user stop desktop-recording.service
          notify-send "Recording stopped" "Check ~/Videos"
          ;;
      esac
    '';
  };
in {
  home.packages = [capture];
  wayland.windowManager.hyprland.settings.bind = [
    ", Print, exec, desktop-capture Copy"
    "$mainMod, Print, exec, desktop-capture Region"
    "$mainMod SHIFT, Print, exec, desktop-capture Annotate"
    "$mainMod SHIFT, 3, exec, desktop-capture Screen"
    "$mainMod SHIFT, 4, exec, desktop-capture Region"
    "$mainMod SHIFT, 5, exec, desktop-capture"
  ];
}
