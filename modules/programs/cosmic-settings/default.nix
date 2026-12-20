{
  lib,
  pkgs,
  config,
  modules,
  ...
}:
let
  inherit (lib) types;
  cfg = config.programs.cosmic-settings;
  udev = config.providers.devices.libudev.package;
  libinput = pkgs.libinput.override {
    inherit udev;
    wacomSupport = false;
  };
in
{
  imports = [
    modules.pipewire
  ];

  options = {
    programs.cosmic-settings = {
      enable = lib.mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to enable [cosmic-settings](${pkgs.cosmic-settings.meta.homepage}).
        '';
      };
      package = lib.mkOption {
        type = types.package;
        default = pkgs.cosmic-settings.override (
          lib.optionalAttrs (udev != null) {
            inherit udev;
            inherit libinput;
            pipewire = config.programs.pipewire.package;
          }
        );
        defaultText = lib.literalExpression "pkgs.cosmic-settings";
        description = ''
          The package to use for `cosmic-settings`.
        '';
      };
      daemon.package = lib.mkOption {
        type = types.package;
        default = pkgs.cosmic-settings-daemon.override (
          lib.optionalAttrs (udev != null) {
            inherit udev;
            inherit libinput;
            pipewire = config.programs.pipewire.package;
          }
        );
        defaultText = lib.literalExpression "pkgs.cosmic-settings-daemon";
        description = ''
          The package to use for `cosmic-settings-daemon`.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
      cfg.daemon.package
    ];
  };
}
