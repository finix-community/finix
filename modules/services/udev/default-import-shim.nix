# TODO: remove once users have had time to migrate to the eudev module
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
        `services.udev` is no longer imported by default and has been renamed to `services.eudev`.
        Add the eudev module to your imports, e.g. `modules.eudev`.
      '';
    }
  ];
}
