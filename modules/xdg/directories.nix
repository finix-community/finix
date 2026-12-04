{ config, lib, ... }:
let
  cfg = config.xdg.directories;
in
{
  options.xdg.directories = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to define environment variables for some directories from [XDG Base Directory specification](https://specifications.freedesktop.org/basedir-spec/latest/).
        Namely:
        - `$XDG_CACHE_HOME`
        - `$XDG_CONFIG_HOME`
        - `$XDG_DATA_HOME`
        - `$XDG_STATE_HOME`
      '';
    };

    cache-home = lib.mkOption {
      type = lib.types.str;
      default = "@{HOME}/.cache/";
      description = "Value of `$XDG_CACHE_HOME` environment variable";
    };

    config-home = lib.mkOption {
      type = lib.types.str;
      default = "@{HOME}/.config/";
      description = "Value of `$XDG_CONFIG_HOME` environment variable";
    };

    data-home = lib.mkOption {
      type = lib.types.str;
      default = "@{HOME}/.local/share/";
      description = "Value of `$XDG_DATA_HOME` environment variable";
    };

    state-home = lib.mkOption {
      type = lib.types.str;
      default = "@{HOME}/.local/state/";
      description = "Value of `$XDG_STATE_HOME` environment variable";
    };
  };

  config = lib.mkIf cfg.enable {
    security.pam.environment = {
      XDG_CACHE_HOME.default = lib.mkDefault cfg.cache-home;
      XDG_CONFIG_HOME.default = lib.mkDefault cfg.config-home;
      XDG_DATA_HOME.default = lib.mkDefault cfg.data-home;
      XDG_STATE_HOME.default = lib.mkDefault cfg.state-home;
    };
  };
}
