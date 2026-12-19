# TODO: remove once users have had time to add the udev module to their imports
{ config, lib, ... }:
{
  options.services.udev.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    visible = false;
    internal = true;
  };

  config.assertions = [
    {
      assertion = !config.services.udev.enable;
      message = ''
        `services.udev` is no longer imported by default. Add the udev
        module to your imports, e.g. `modules.udev`.
      '';
    }
  ];
}
