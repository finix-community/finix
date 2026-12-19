{
  lib,
  pkgs,
  config,
  modules,
  ...
}:
let
  inherit (lib) types;
  cfg = config.programs.cosmic-applets;
  udev = config.providers.devices.libudev.package;
in
{
  imports = [
    modules.pipewire
  ];

  options = {
    programs.cosmic-applets = {
      enable = lib.mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to enable [cosmic-applets](${pkgs.cosmic-applets.meta.homepage}).
        '';
      };
      package = lib.mkOption {
        type = types.package;
        default = pkgs.cosmic-applets.override (
          lib.optionalAttrs (udev != null) {
            inherit udev;
            libinput = pkgs.libinput.override {
              inherit udev;
              wacomSupport = false;
            };
          }
        );
        defaultText = lib.literalExpression "pkgs.cosmic-applets";
        description = ''
          The package to use for `cosmic-applets`.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];
  };
}
