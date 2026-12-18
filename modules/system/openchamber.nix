{inputs, ...}: {
  flake.modules.nixos.openchamber = {pkgs, ...}: let
    user = "openchamber";
    home = "/var/lib/openchamber";
    secrets = "/etc/openchamber";
    backup = "${secrets}/backup";
  in {
    imports = [inputs.openchamber.nixosModules.openchamber];

    users.groups.${user} = {};
    users.users.${user} = {
      isSystemUser = true;
      group = user;
      inherit home;
      createHome = true;
      homeMode = "0700";
      shell = pkgs.bashInteractive;
    };

    services.openchamber = {
      enable = true;
      inherit user;
      host = "127.0.0.1";
      port = 3000;
      openFirewall = false;
    };

    systemd.tmpfiles.rules = [
      "d ${home}/workspaces 0700 ${user} ${user} -"
      "d ${secrets} 0700 root root -"
      "d ${backup} 0700 root root -"
    ];

    systemd.services.openchamber = {
      after = ["network-online.target" "systemd-tmpfiles-setup.service"];
      wants = ["network-online.target"];
      unitConfig.ConditionPathExists = [
        "${secrets}/ui-password"
        "${secrets}/plugin-key"
      ];
      environment = {
        SHELL = "${pkgs.bashInteractive}/bin/bash";
        OPENCHAMBER_UI_PASSWORD_FILE = "%d/ui-password";
        OPENCHAMBER_PLUGIN_KEY_FILE = "%d/plugin-key";
      };
      serviceConfig = {
        UMask = "0077";
        ProtectHome = true;
        # Use the upstream file-based authentication directly, without
        # putting the password itself into the service environment.
        LoadCredential = [
          "ui-password:${secrets}/ui-password"
          "plugin-key:${secrets}/plugin-key"
        ];
      };
    };

    # The notebook is also a server: prevent lid/desktop idle sleep.
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
      IdleAction = "ignore";
    };

    systemd.sleep.settings.Sleep = {
      AllowSuspend = false;
      AllowHibernation = false;
      AllowSuspendThenHibernate = false;
      AllowHybridSleep = false;
    };

    environment.systemPackages = [pkgs.openssl pkgs.restic pkgs.rclone];

    # Never assume a backup destination or credentials. The timer is a no-op
    # until all three files exist and the repository has been initialized.
    systemd.services.openchamber-backup = {
      description = "Encrypted, quiescent backup of OpenChamber";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      unitConfig.ConditionPathExists = [
        "${backup}/repository"
        "${backup}/password"
        "${backup}/rclone.conf"
        "${secrets}/ui-password"
        "${secrets}/plugin-key"
      ];

      path = [pkgs.restic pkgs.rclone pkgs.systemd pkgs.coreutils];
      environment = {
        RESTIC_REPOSITORY_FILE = "${backup}/repository";
        RESTIC_PASSWORD_FILE = "${backup}/password";
        RCLONE_CONFIG = "${backup}/rclone.conf";
      };

      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
        RuntimeDirectory = "openchamber-backup";
        TimeoutStartSec = "2h";
        # Also runs on failure, cancellation or timeout. Only restart a
        # service that the backup intended to stop.
        ExecStopPost = "${pkgs.writeShellScript "openchamber-backup-resume" ''
          if [ -f /run/openchamber-backup/restart ]; then
            ${pkgs.systemd}/bin/systemctl --no-block start openchamber.service
          fi
        ''}";
      };

      script = ''
        set -euo pipefail
        # Check connectivity and credentials before interrupting the server.
        restic snapshots --latest 1 >/dev/null
        case "$(systemctl show -p ActiveState --value openchamber.service)" in
          active)
            touch /run/openchamber-backup/restart
            systemctl stop openchamber.service
            ;;
          inactive|failed)
            ;;
          *)
            echo "OpenChamber is changing state; skipping backup." >&2
            exit 1
            ;;
        esac
        restic backup ${home} ${secrets}/ui-password ${secrets}/plugin-key
      '';
    };

    systemd.timers.openchamber-backup = {
      description = "Daily OpenChamber backup";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "*-*-* 04:00:00";
        # Do not interrupt a writing session immediately after a missed run.
        Persistent = false;
      };
    };
  };
}
