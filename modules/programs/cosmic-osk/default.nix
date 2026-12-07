{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.programs.cosmic-osk;
  inherit (lib) types;
in
{
  options.programs.cosmic-osk = {
    enable = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable [cosmic-osk](${pkgs.cosmic-osk.meta.homepage}).
      '';
    };

    package = lib.mkOption {
      type = types.package;
      default = pkgs.cosmic-osk.override (
        lib.optionalAttrs (config.programs.libudev.package != null) {
          udev = config.programs.libudev.package;
        }
      );
      defaultText = lib.literalExpression "pkgs.cosmic-osk";
      description = ''
        The package to use for `cosmic-osk`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
