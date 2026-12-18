{inputs, ...}: {
  flake.modules.nixos.openchamber = {
    lib,
    pkgs,
    pkgs-unstable,
    ...
  }: let
    stateDir = "/var/lib/openchamber";
    secretsDir = "/etc/openchamber-secrets";
    backupScript = pkgs.writeShellScript "openchamber-backup" (builtins.readFile ./openchamber-backup.sh);
  in {
    imports = [inputs.openchamber.nixosModules.openchamber];

    # Do not give agents access to luisb's home or Docker socket.
    users.groups.openchamber = {};
    users.users.openchamber = {
      isSystemUser = true;
      group = "openchamber";
      home = stateDir;
      createHome = true;
      homeMode = "0700";
    };

    services.openchamber = {
      enable = true;
      user = "openchamber";
      host = "127.0.0.1";
      port = 3000;
      openFirewall = false;
      uiPasswordFile = "${secretsDir}/ui-password";
    };

    systemd.services.openchamber = {
      wants = ["network-online.target"];
      after = ["network-online.target"];
      unitConfig.ConditionPathExists = "${secretsDir}/ui-password";

      # Claude Code is managed by Nix rather than an in-app binary installer.
      path = [pkgs-unstable.claude-code pkgs.ripgrep];
      preStart = lib.mkBefore ''
        if [ -z "$(cat "$CREDENTIALS_DIRECTORY/ui-password")" ]; then
          echo "OpenChamber UI password is empty" >&2
          exit 1
        fi
        mkdir -p "$HOME/workspaces"
      '';
      serviceConfig = {
        ProtectHome = true;
        UMask = "0077";
        RuntimeDirectoryMode = "0700";
      };
    };

    # This laptop also acts as a server when its lid is closed.
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
      IdleAction = "ignore";
    };
    systemd.sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
      AllowSuspendThenHibernate = "no";
      AllowHybridSleep = "no";
    };

    # Root owns the backup credentials; the agent cannot read them.
    systemd.services.openchamber-backup = {
      description = "Encrypted backup of OpenChamber state and workspaces";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      unitConfig.ConditionPathExists = "${secretsDir}/backup.env";
      path = [pkgs.restic pkgs.rclone pkgs.systemd pkgs.coreutils];
      environment.OPENCHAMBER_STATE_DIR = stateDir;

      serviceConfig = {
        Type = "oneshot";
        EnvironmentFile = "${secretsDir}/backup.env";
        RuntimeDirectory = "openchamber-backup";
        RuntimeDirectoryMode = "0700";
        UMask = "0077";
        TimeoutStartSec = "2h";
      };

      script = "${backupScript}";

      # Runs even if the backup fails or times out after stopping the server.
      postStop = "${backupScript} resume";
    };

    systemd.timers.openchamber-backup = {
      description = "Daily OpenChamber backup (when configured)";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "*-*-* 04:00:00";
        # Do not interrupt a writing session to catch up on a missed backup.
        Persistent = false;
      };
    };
  };
}
