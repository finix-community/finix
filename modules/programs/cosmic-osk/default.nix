{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.programs.cosmic-osk;
  inherit (lib) types;

  # gardendevd needs libudev-garden; mdevd/keventd need libudev-zero
  udevApi =
    if config.services.gardendevd.enable then
      pkgs.libudev-garden
    else if config.services.mdevd.enable || config.services.keventd.enable then
      pkgs.libudev-zero
    else
      null;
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
        lib.optionalAttrs (udevApi != null) {
          udev = udevApi;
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
