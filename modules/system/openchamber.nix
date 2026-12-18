{inputs, ...}: {
  flake.modules.nixos.openchamber = {pkgs, ...}: let
    user = "openchamber";
    home = "/var/lib/openchamber";
    secrets = "/etc/openchamber";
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
      # The upstream policy reader must be able to traverse /etc/openchamber.
      # The credentials themselves remain readable only by root.
      "d ${secrets} 0711 root root -"
      "z ${secrets}/ui-password 0600 root root -"
      "z ${secrets}/plugin-key 0600 root root -"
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

    environment.systemPackages = [pkgs.openssl];
  };
}
