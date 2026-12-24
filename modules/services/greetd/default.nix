{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.greetd;
  format = pkgs.formats.toml { };

  configFile = format.generate "greetd.toml" cfg.settings;

  session_rundir =
    if config.services.sessiond.enable then
      "${config.services.sessiond.package}/lib/security/pam_sessiond.so"
    else if config.services.elogind.enable then
      "${pkgs.elogind}/lib/security/pam_elogind.so"
    else if config.services.seatd.enable then
      "${pkgs.pam_rundir}/lib/security/pam_rundir.so"
    else
      null;
in
{
  options.services.greetd = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [greetd](${pkgs.greetd.meta.homepage}) as a system service.
      '';
    };

    settings = lib.mkOption {
      inherit (format) type;
      default = { };
      description = ''
        `greetd` configuration. See {manpage}`greetd(5)`
        for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.greetd.settings = {
      terminal.vt = lib.mkDefault "next";
      default_session = {
        command = lib.mkDefault "${pkgs.greetd}/bin/agreety";
        user = "greeter";
      };
    };

    finit.services.greetd = {
      description = "greeter daemon";
      runlevel = "34";
      conditions = [
        "service/syslogd/ready"
      ]
      ++ lib.optionals config.services.sessiond.enable [ "service/sessiond/ready" ]
      ++ lib.optionals config.services.elogind.enable [ "service/elogind/ready" ]
      ++ lib.optionals config.services.seatd.enable [ "service/seatd/ready" ];
      command = "${pkgs.greetd}/bin/greetd --config ${configFile}";
      cgroup.user = { };
    };

    users.users = {
      greeter = {
        isSystemUser = true;
        group = "greeter";
        extraGroups = [
          "video"
        ]
        ++ lib.optionals config.services.elogind.enable [
          "render"
        ]
        ++ lib.optionals config.services.seatd.enable [
          config.services.seatd.group
        ];
      };
    };

    users.groups = {
      greeter = { };
    };

    finit.tmpfiles.rules = [
      "d /var/cache/tuigreet - greeter greeter"
    ];

    security.pam = {
      enable = true;
      services.greetd.rules =
        let
          inherit (config.security.pam) defaultRules;
        in
        lib.mkMerge [
          defaultRules
          {
            auth.unix.settings.nullok = true;

            session = {
              loginuid = {
                order = defaultRules.session.unix.order + 100;
                control = "required";
                modulePath = "pam_loginuid.so";
              };
              limits = {
                order = defaultRules.session.unix.order + 200;
                control = "required";
                modulePath = "pam_limits.so";
              };
              lastlog = {
                order = defaultRules.session.unix.order + 500;
                control = "required";
                modulePath = "${pkgs.util-linux.lastlog}/lib/security/pam_lastlog2.so";
                settings.silent = true;
              };
              rundir = lib.mkIf (session_rundir != null) {
                order = defaultRules.session.unix.order + 1800;
                control = "optional";
                modulePath = session_rundir;
              };
            };
          }
        ];
    };

  };
}
