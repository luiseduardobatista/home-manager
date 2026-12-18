{config, ...}: let
  npmPrefix = "${config.home.homeDirectory}/.npm-global";
in {
  # Prefixo gravável para `npm install -g`; o Node/npm vem de outros módulos (ex.: neovim).
  home.sessionVariables.NPM_CONFIG_PREFIX = npmPrefix;
  home.sessionPath = ["${npmPrefix}/bin"];

  # hm-session-vars é pulado quando __HM_SESS_VARS_SOURCED já está no ambiente
  # (herdado do systemd --user), então garante o prefixo e o PATH no próprio fish.
  # `set -q` preserva um valor já definido, como o do pi.
  programs.fish.shellInit = ''
    set -q NPM_CONFIG_PREFIX; or set -gx NPM_CONFIG_PREFIX ${npmPrefix}
    contains ${npmPrefix}/bin $PATH; or set -gx PATH ${npmPrefix}/bin $PATH
  '';
}
