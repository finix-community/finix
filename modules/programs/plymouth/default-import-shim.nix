# TODO: remove once users have had time to add the plymouth module to their imports
{ config, lib, ... }:
{
  options.programs.plymouth.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    visible = false;
    internal = true;
  };

  config.assertions = [
    {
      assertion = !config.programs.plymouth.enable;
      message = ''
        `programs.plymouth` is no longer imported by default. Add the plymouth
        module to your imports, e.g. `modules.plymouth`.
      '';
    }
  ];
}
