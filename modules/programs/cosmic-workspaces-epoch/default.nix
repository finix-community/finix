{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) types;
  cfg = config.programs.cosmic-workspaces-epoch;
  libinput = pkgs.libinput.override {
    udev = config.programs.libudev.package;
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
        lib.optionalAttrs (config.programs.libudev.package != null) {
          udev = config.programs.libudev.package;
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
