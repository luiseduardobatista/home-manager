{config, ...}: {
  flake.modules.homeManager.luis = {
    lib,
    pkgs,
    nixGL,
    isNixOS,
    substituters,
    trustedPublicKeys,
    ...
  }: {
    imports = with config.flake.modules.homeManager; [
      gnome
      niri
      fonts
      gui
      onepassword
      alacritty
      cli
      codex-desktop
      zoxide
      flameshot
      foot
      ghostty
      handy
      git
      kitty
      mise
      neovim
      npm
      ssh
      tmux
      wezterm
      whisper
      flatpak
      jetbrains-toolbox
      dev-langs
      helix
      noctalia
      zed
      opencode
      openchamber
      pi
      fish
      zsh
      starship
    ];

    targets.genericLinux.enable = !isNixOS;
    targets.genericLinux.nixGL.packages = lib.mkIf (!isNixOS) nixGL.packages;

    home = {
      username = "luisb";
      homeDirectory = "/home/luisb";
      sessionVariables = {
        BROWSER = "firefox";
        TERMINAL = "foot";
        NIXOS_OZONE_WL = 1;
      };
    };

    xdg.userDirs = lib.mkIf isNixOS {
      enable = true;
      createDirectories = true;
    };

    home.packages = lib.optionals (!isNixOS) [
      pkgs.cachix
    ];

    nix = lib.mkIf (!isNixOS) {
      package = pkgs.nix;
      settings = {
        inherit substituters;
        trusted-public-keys = trustedPublicKeys;
      };
    };

    programs.home-manager.enable = true;
    systemd.user.startServices = "sd-switch";
    home.stateVersion = "26.05";
  };
}
