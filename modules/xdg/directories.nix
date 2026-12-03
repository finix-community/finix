{ config, lib, ... }:
let
  cfg = config.xdg.directories;
in
{
  options.xdg.directories =
    let
      mkXdgHome =
        name: default:
        lib.mkOption {
          type = lib.types.str;
          default = "@{HOME}/${default}/";
          description = "Value of `$XDG_${name}_HOME` environment variable";
        };
    in
    {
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

      cache-home = mkXdgHome "CACHE" ".cache";
      config-home = mkXdgHome "CONFIG" ".config";
      data-home = mkXdgHome "DATA" ".local/share";
      state-home = mkXdgHome "STATE" ".local/state";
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
