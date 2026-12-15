# TODO: remove once users have had time to add the mdevd module to their imports
{ config, lib, ... }:
{
  options.services.mdevd.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    visible = false;
    internal = true;
  };

  config.assertions = [
    {
      assertion = !config.services.mdevd.enable;
      message = ''
        `services.mdevd` is no longer imported by default. Add the mdevd
        module to your imports, e.g. `modules.mdevd`.
      '';
    }
  ];
}
