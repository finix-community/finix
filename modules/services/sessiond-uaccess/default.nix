{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.sessiond-uaccess;

  configFile = pkgs.writeTextDir "00-nixos.lua" cfg.extraConfig;
in
{
  options.services.sessiond-uaccess = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [sessiond](${pkgs.sessiond-uaccess.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.sessiond-uaccess.override (
        lib.optionalAttrs (config.programs.libudev.package != null) {
          udev = config.programs.libudev.package;
        }
      );
      defaultText = lib.literalExpression "pkgs.sessiond-uaccess";
      description = ''
        The package to use for `sessiond-uaccess`.
      '';
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable debug logging.
      '';
    };

    extraConfig = lib.mkOption {
      type = lib.types.lines;
      default = "";
      example = ''
        device {
          access = "rw",
          match = function(dev)
            return dev.subsystem == "backlight"
          end,
        }
      '';
      description = ''
        Additional `lua` rules loaded after the packaged `sessiond-uaccess` rules. See [upstream documentation](https://r0chd.tngl.io/sessiond/clients/client-uaccess.html)
        for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    finit.services.sessiond-uaccess = {
      description = "grant device access to active local sessions";
      conditions = "service/sessiond/ready";
      command =
        "${lib.getExe cfg.package} --log-target syslog --rules-dirs ${cfg.package}/share/sessiond-uaccess/rules "
        + lib.optionalString (cfg.extraConfig != "") "--rules-dirs ${configFile}";
      environment =
        if cfg.debug then
          {
            LOG_LEVEL = "debug";
          }
        else
          {
            LOG_LEVEL = lib.mkDefault "info";
          };
    };
  };
}
