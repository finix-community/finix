# TODO: remove once users have had time to add the keventd module to their imports
{ config, lib, ... }:
{
  options.services.keventd.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    visible = false;
    internal = true;
  };

  config.assertions = [
    {
      assertion = !config.services.keventd.enable;
      message = ''
        `services.keventd` is no longer imported by default. Add the keventd
        module to your imports, e.g. `modules.keventd`.
      '';
    }
  ];
}
