{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) types;
in
{
  options.programs.libudev.package = lib.mkOption {
    type = types.nullOr types.package;
    default =
      if config.services.gardendevd.enable then
        pkgs.libudev-garden
      else if config.services.mdevd.enable || config.services.keventd.enable then
        pkgs.libudev-zero
      else
        null;
    defaultText = lib.literalExpression "null";
    description = ''
      The package to use for `libudev`.
    '';
  };
}
