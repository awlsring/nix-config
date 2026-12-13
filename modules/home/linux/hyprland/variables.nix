{...}: {
  # UWSM supplies the session type, desktop and agent environment.
  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    QT_QPA_PLATFORM = "wayland;xcb";
    GRIMBLAST_HIDE_CURSOR = "0";
  };
}
