# TODO: remove once users have had time to add the gardendevd module to their imports
{ config, lib, ... }:
{
  options.services.gardendevd.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    visible = false;
    internal = true;
  };

  config.assertions = [
    {
      assertion = !config.services.gardendevd.enable;
      message = ''
        `services.gardendevd` is no longer imported by default. Add the gardendevd
        module to your imports, e.g. `modules.gardendevd`.
      '';
    }
  ];
}
