{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.programs.cosmic-term;
  inherit (lib) types;
in
{
  options.programs.cosmic-term = {
    enable = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable [cosmic-term](${pkgs.cosmic-term.meta.homepage}).
      '';
    };
    package = lib.mkOption {
      type = types.package;
      default = pkgs.cosmic-term.override (
        lib.optionalAttrs (config.programs.libudev.package != null) {
          libinput = pkgs.libinput.override {
            udev = config.programs.libudev.package;
            wacomSupport = false;
          };
        }
      );
      defaultText = lib.literalExpression "pkgs.cosmic-term";
      description = ''
        The package to use for `cosmic-term`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];
  };
}
