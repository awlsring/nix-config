{pkgs}: let
  version = "0.3.0";
  src = pkgs.fetchFromGitHub {
    owner = "superninjv";
    repo = "airpods-helper";
    rev = "1d10ad1b33b31a92fd9fdb33c27b66a70f4873c6";
    hash = "sha256-PbJpAJasb4kLO98yhLn/VeNKF4vt0Q4qE89gVQlif40=";
  };
in {
  tools = pkgs.rustPlatform.buildRustPackage {
    inherit src version;
    pname = "airpods-helper";
    cargoHash = "sha256-FikPVXAXRQUUu+JQxKr8k+C0tUXdOhD2iEglKxTYla8=";
    nativeBuildInputs = [pkgs.pkg-config];
    buildInputs = [pkgs.dbus];
  };
  app = pkgs.rustPlatform.buildRustPackage {
    inherit src version;
    pname = "airpods-app";
    cargoHash = "sha256-mYej8WL0jhYT29wWd7eSj8kXbhibIVsQlqc0ojcocMI=";
    cargoRoot = "app/src-tauri";
    buildAndTestSubdir = "app/src-tauri";
    nativeBuildInputs = with pkgs; [pkg-config wrapGAppsHook3];
    buildInputs = with pkgs; [gtk3 webkitgtk_4_1 libsoup_3 libayatana-appindicator];
    # The daemon already lives in the user session. Closing an on-demand
    # settings window should not leave another copy hidden in the tray.
    postPatch = ''
      substituteInPlace app/src-tauri/src/main.rs \
        --replace-fail '.on_window_event(|window, event|' '.on_window_event(move |window, event|' \
        --replace-fail '&& window.label() == "main"' '&& start_hidden && window.label() == "main"'
    '';
    postInstall = ''
      install -Dm644 app/src-tauri/icons/icon.png "$out/share/icons/hicolor/256x256/apps/airpods-helper.png"
    '';
    preFixup = ''
      gappsWrapperArgs+=(--prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath [pkgs.libayatana-appindicator]}")
    '';
  };
}
