{
  lib,
  pkgs,
  config,
  modules,
  ...
}:
let
  cfg = config.programs.cosmic-greeter;
  inherit (lib) types;
  udev = config.providers.devices.libudev.package;
in
{
  imports = [
    modules.accounts-daemon
    modules.cosmic-comp
    modules.greetd
  ];

  options.programs.cosmic-greeter = {
    enable = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable [cosmic-greeter](${pkgs.cosmic-greeter.meta.homepage}).
      '';
    };

    package = lib.mkOption {
      type = types.package;
      default = pkgs.cosmic-greeter.override (
        lib.optionalAttrs (udev != null) {
          withLogind = config.services.elogind.enable;
          withSystemd = false;
          inherit udev;
          libinput = pkgs.libinput.override {
            inherit udev;
            wacomSupport = false;
          };
        }
      );
      defaultText = lib.literalExpression "pkgs.cosmic-greeter";
      description = ''
        The package to use for `cosmic-greeter`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    programs.cosmic-comp.enable = true;

    services.accounts-daemon.enable = true;
    services.greetd.enable = true;
    services.greetd.settings.default_session = {
      user = lib.mkForce "cosmic-greeter";
      command = ''${lib.getExe' pkgs.dbus "dbus-run-session"} -- ${lib.getExe' pkgs.coreutils "env"} XCURSOR_THEME="''${XCURSOR_THEME:-Pop}" ${lib.getExe' cfg.package "cosmic-greeter-start"}'';
    };

    finit.services.cosmic-greeter-daemon = {
      description = "COSMIC greeter D-Bus daemon";
      command = lib.getExe' cfg.package "cosmic-greeter-daemon";
      conditions = [
        "service/dbus/ready"
      ];
      restart-max = 10;
      notify = "none";
    };

    finit.services.greetd.conditions = [
      "service/accounts-daemon/ready"
      "service/cosmic-greeter-daemon/ready"
    ]
    ++ lib.optionals config.services.sessiond.enable [ "service/sessiond/ready" ]
    ++ lib.optionals config.services.elogind.enable [ "service/elogind/ready" ]
    ++ lib.optionals config.services.seatd.enable [ "service/seatd/ready" ];

    finit.tmpfiles.rules = [
      "d /run/cosmic-greeter 0755 cosmic-greeter cosmic-greeter -"
      "d /var/lib/cosmic-greeter 0750 cosmic-greeter cosmic-greeter -"
    ];

    users.groups.cosmic-greeter = { };
    users.users.cosmic-greeter = {
      description = "COSMIC login greeter user";
      isSystemUser = true;
      home = "/var/lib/cosmic-greeter";
      createHome = true;
      group = "cosmic-greeter";
      extraGroups = lib.optionals config.services.seatd.enable [ config.services.seatd.group ];
    };

    services.dbus.packages = [ cfg.package ];

    # Required for screen locker
    security.pam.services.cosmic-greeter.rules = {
      account.login = {
        order = 10000;
        control = "include";
        modulePath = "login";
      };
      auth.login = {
        order = 10000;
        control = "include";
        modulePath = "login";
      };
      password.login = {
        order = 10000;
        control = "include";
        modulePath = "login";
      };
      session.login = {
        order = 10000;
        control = "include";
        modulePath = "login";
      };
    };
  };
}
