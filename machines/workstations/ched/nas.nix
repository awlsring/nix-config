{config, pkgs, ...}: let
  user = config.machine.username;
  mountPoint = "${config.users.users.${user}.home}/NAS";
  share = "//10.0.10.180/awlsring";
  stateDir = "/var/lib/ched-nas";
  credentials = "${stateDir}/credentials";

  # Keep the password out of the flake, process arguments and shell history.
  saveLogin = pkgs.writeShellApplication {
    name = "save-nas-login";
    runtimeInputs = [pkgs.coreutils pkgs.samba pkgs.systemd];
    text = ''
      umask 077
      install -d -m 0700 ${stateDir}
      tmp=$(mktemp ${stateDir}/.credentials.XXXXXXXX)
      trap 'rm -f "$tmp"' EXIT
      echo "TrueNAS · ${share}"
      read -r -p "SMB username [${user}]: " login
      password=$(systemd-ask-password --echo=no "NAS password:")
      [[ -n "$password" ]] || exit 1
      printf 'username=%s\npassword=%s\n' "''${login:-${user}}" "$password" > "$tmp"
      unset password
      smbclient -s /dev/null ${share} --client-protection=encrypt -A "$tmp" -c pwd
      mv -f "$tmp" ${credentials}
      echo "Saved login for ${mountPoint}. An existing mount uses it on the next connection."
    '';
  };
in {
  boot.supportedFilesystems = ["cifs"];
  systemd.automounts = [{
    where = mountPoint;
    wantedBy = ["multi-user.target"];
    automountConfig = {
      DirectoryMode = "0700";
      TimeoutIdleSec = "10min";
    };
  }];
  systemd.mounts = [{
    what = share;
    where = mountPoint;
    type = "cifs";
    options = builtins.concatStringsSep "," [
      "credentials=${credentials}"
      "uid=${user}" "gid=users" "forceuid" "forcegid"
      "file_mode=0600" "dir_mode=0700"
      "vers=3.1.1" "seal" "nosuid" "nodev" "noexec" "_netdev"
    ];
    mountConfig.TimeoutSec = "15s";
  }];

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "nas-login" ''
      exec /run/wrappers/bin/sudo ${saveLogin}/bin/save-nas-login
    '')
  ];
}
