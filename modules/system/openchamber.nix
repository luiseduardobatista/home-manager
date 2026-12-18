{inputs, ...}: {
  flake.modules.nixos.openchamber = {config, lib, pkgs, ...}: let
    user = "luisb";
    home = config.users.users.${user}.home;
    state = "/var/lib/openchamber";
    secrets = "/etc/openchamber";
  in {
    imports = [inputs.openchamber.nixosModules.openchamber];

    services.openchamber = {
      enable = true;
      inherit user;
      host = "127.0.0.1";
      port = 3000;
      openFirewall = false;
    };

    systemd.tmpfiles.rules = [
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
      # Keep the existing server profile and OpenCode session database in place.
      # The upstream module sets HOME to the real home of the named user.
      preStart = ''
        mkdir -p ${state}/workspaces
      '';
      environment = {
        OPENCHAMBER_DATA_DIR = "${state}/.config/openchamber";
        OPENCODE_CONFIG_DIR = lib.mkForce "${state}/.config/opencode";
        XDG_CONFIG_HOME = "${state}/.config";
        XDG_DATA_HOME = "${state}/.local/share";
        XDG_STATE_HOME = "${state}/.local/state";
        XDG_CACHE_HOME = "${state}/.cache";
        # Keep Home Manager Git identity/includes despite the separate XDG config.
        GIT_CONFIG_GLOBAL = "${home}/.config/git/config";
        SSH_AUTH_SOCK = "${home}/.1password/agent.sock";
        SHELL = "${pkgs.bashInteractive}/bin/bash";
        OPENCHAMBER_UI_PASSWORD_FILE = "%d/ui-password";
        OPENCHAMBER_PLUGIN_KEY_FILE = "%d/plugin-key";
      };
      serviceConfig = {
        UMask = "0077";
        # Hide only the desktop profile's ambient AI configuration. Project-local
        # .opencode/.agents/.claude content remains usable. Missing paths are OK.
        InaccessiblePaths = [
          "-${home}/.config/openchamber"
          "-${home}/.config/opencode"
          "-${home}/.opencode"
          "-${home}/.agents/skills"
          "-${home}/.claude/skills"
          "-${home}/.claude/CLAUDE.md"
          "-${home}/AGENTS.md"
          "-${home}/CLAUDE.md"
          "-${home}/opencode.json"
          "-${home}/opencode.jsonc"
        ];
        # systemd adopts the existing directory for the new user at startup.
        StateDirectory = "openchamber";
        StateDirectoryMode = "0700";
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
