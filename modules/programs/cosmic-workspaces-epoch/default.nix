{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) types;
  cfg = config.programs.cosmic-workspaces-epoch;
  udev = config.providers.devices.libudev.package;
  libinput = pkgs.libinput.override {
    inherit udev;
    wacomSupport = false;
  };
in
{
  options.programs.cosmic-workspaces-epoch = {
    enable = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable [cosmic-workspaces-epoch](${pkgs.cosmic-workspaces-epoch.meta.homepage}).
      '';
    };
    package = lib.mkOption {
      type = types.package;
      default = pkgs.cosmic-workspaces-epoch.override (
        lib.optionalAttrs (udev != null) {
          inherit udev;
          inherit libinput;
        }
      );
      defaultText = lib.literalExpression "pkgs.cosmic-workspaces-epoch";
      description = ''
        The package to use for `cosmic-workspaces-epoch`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
