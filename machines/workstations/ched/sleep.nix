{
  lib,
  pkgs,
  ...
}: let
  sample = "${pkgs.python3}/bin/python3 ${./sleep-drain.py}";
in {
  # The systemd initrd reads HibernateLocation from EFI, including the
  # current swapfile offset. Do not bake a filesystem extent into Git.
  boot.initrd.systemd.enable = true;
  swapDevices = [
    {
      device = "/swapfile";
      size = 52 * 1024; # MiB
    }
  ];

  systemd.sleep.settings.Sleep = {
    AllowHibernation = true;
    AllowSuspendThenHibernate = true;
    HibernateDelaySec = "1h";
    HibernateOnACPower = true;
  };

  # Keep ordinary suspend as a fallback if hibernation is unavailable.
  # Preserve the existing docked-lid policy.
  services.logind.settings.Login = {
    SleepOperation = "suspend-then-hibernate suspend";
    HandleLidSwitch = lib.mkForce "sleep";
    HandlePowerKey = lib.mkForce "sleep";
    HandleSuspendKey = "sleep";
  };

  # Follow sleep.target so manual suspend and lid/idle sleep are both covered.
  systemd.services.sleep-drain = {
    description = "Measure battery drain across sleep";
    wantedBy = ["sleep.target"];
    before = ["sleep.target"];
    unitConfig.StopWhenUnneeded = true;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      RuntimeDirectory = "sleep-drain";
      ExecStart = "${sample} start";
      ExecStop = "${sample} end";
      SyslogIdentifier = "sleep-drain";
    };
  };
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "sleep-drain" ''
      exec ${pkgs.systemd}/bin/journalctl --no-pager -o short-iso -t sleep-drain -n 30 "$@"
    '')
  ];
}
