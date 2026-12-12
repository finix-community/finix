{
  lib,
  pkgs,
  config,
  modules,
  ...
}:
let
  inherit (lib) types;
  cfg = config.programs.cosmic-osd;
  libinput = pkgs.libinput.override {
    udev = config.programs.libudev.package;
    wacomSupport = false;
  };
in
{
  imports = [ modules.pipewire ];

  options.programs.cosmic-osd = {
    enable = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable [cosmic-osd](${pkgs.cosmic-osd.meta.homepage}).
      '';
    };
    package = lib.mkOption {
      type = types.package;
      default = pkgs.cosmic-osd.override (
        lib.optionalAttrs (config.programs.libudev.package != null) {
          udev = config.programs.libudev.package;
          inherit libinput;
          pipewire = config.programs.pipewire.package;
        }
      );
      defaultText = lib.literalExpression "pkgs.cosmic-osd";
      description = ''
        The package to use for `cosmic-osd`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
