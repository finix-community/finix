{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.autologin;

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
  options.services.autologin = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [autologin](${pkgs.autologin.meta.homepage}) as a system service.
      '';
    };

    user = lib.mkOption {
      type = lib.types.str;
      description = ''
        User account under which `autologin` runs.

        ::: {.note}
        You are responsible for ensuring the user exists before the `autologin` service starts.
        :::
      '';
    };

    command = lib.mkOption {
      type = lib.types.path;
      description = ''
        Command to execute once {option}`user` is logged in on `tty1`.
      '';
      example = lib.literalExpression ''
        pkgs.writeShellScript "autologin.sh" '''
          exec ''${pkgs.dbus}/bin/dbus-run-session -- ''${lib.getExe pkgs.labwc}
        '''
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    security.pam.services.autologin.rules =
      let
        inherit (config.security.pam) defaultRules;
      in
      lib.mkMerge [
        defaultRules
        {
          auth = {
            unix-early = {
              order = defaultRules.auth.unix.order - 1000;
              control = "optional";
              modulePath = "pam_unix.so";
              settings = {
                likeauth = true;
                nullok = true;
              };
            };
            unix.settings.nullok = true;
          };

          session = {
            loginuid = {
              order = defaultRules.session.unix.order + 100;
              control = "required";
              modulePath = "pam_loginuid.so";
            };
            rundir = lib.mkIf (session_rundir != null) {
              order = defaultRules.session.unix.order + 1800;
              control = "optional";
              modulePath = session_rundir;
            };
            lastlog = {
              order = defaultRules.session.unix.order + 500;
              control = "required";
              modulePath = "${pkgs.util-linux.lastlog}/lib/security/pam_lastlog2.so";
              settings.silent = true;
            };
            limits = {
              order = defaultRules.session.unix.order + 2000;
              control = "required";
              modulePath = "pam_limits.so";
            };
          };
        }
      ];

    # autologin is hardcoded to run on tty1
    finit.ttys.tty1.enable = lib.mkForce false;

    finit.services.autologin = {
      command = "${lib.getExe pkgs.autologin} ${cfg.user} ${cfg.command}";
      conditions = [
        "service/syslogd/ready"
      ]
      ++ lib.optionals config.services.sessiond.enable [ "service/sessiond/ready" ]
      ++ lib.optionals config.services.elogind.enable [ "service/elogind/ready" ]
      ++ lib.optionals config.services.seatd.enable [ "service/seatd/ready" ];
      log = { };
      reload-signal = "none";
      cgroup.user = { };
      tty = lib.mkForce "/dev/tty1";
    };
  };
}
