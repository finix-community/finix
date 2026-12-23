{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.openssh;

  configFile = settingsFormat.generate "sshd.conf" cfg.settings;
  settingsFormat =
    let
      # reports boolean as yes / no
      mkValueString =
        v:
        if lib.isInt v then
          toString v
        else if lib.isString v then
          v
        else if true == v then
          "yes"
        else if false == v then
          "no"
        else
          throw "unsupported type ${builtins.typeOf v}: ${(lib.generators.toPretty { }) v}";

      base = pkgs.formats.keyValue {
        listsAsDuplicateKeys = true;
        mkKeyValue = k: v: "${k} ${mkValueString v}";
      };
      # OpenSSH is very inconsistent with options that can take multiple values.
      # For some of them, they can simply appear multiple times and are appended, for others the
      # values must be separated by whitespace or even commas.
      # Consult either sshd_config(5) or, as last resort, the OpehSSH source for parsing
      # the options at servconf.c:process_server_config_line_depth() to determine the right "mode"
      # for each. But fortunaly this fact is documented for most of them in the manpage.
      commaSeparated = [
        "Ciphers"
        "KexAlgorithms"
        "Macs"
      ];
      spaceSeparated = [
        "AuthorizedKeysFile"
        "AllowGroups"
        "AllowUsers"
        "DenyGroups"
        "DenyUsers"
        "HostKey"
        "Port"
      ];
    in
    {
      inherit (base) type;

      generate =
        name: value:
        let
          transformedValue = lib.mapAttrs (
            key: val:
            if lib.isList val then
              if lib.elem key commaSeparated then
                lib.concatStringsSep "," (map toString val)
              else if lib.elem key spaceSeparated then
                lib.concatStringsSep " " (map toString val)
              else
                val
            else
              val
          ) value;
        in
        base.generate name transformedValue;
    };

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
  options.services.openssh = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [openssh](${pkgs.openssh.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.openssh;
      defaultText = lib.literalExpression "pkgs.openssh";
      description = ''
        The package to use for `openssh`.
      '';
    };

    sftp = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether to enable the SFTP subsystem.
        '';
      };

      executable = lib.mkOption {
        type = lib.types.str;
        description = ''
          Path to the SFTP server executable.
        '';
      };

      flags = lib.mkOption {
        type = with lib.types; listOf str;
        default = [ ];
        description = ''
          Additional command-line flags to pass to the SFTP server.
        '';
      };
    };

    settings = lib.mkOption {
      type = lib.types.submodule {
        freeformType = settingsFormat.type;
        options = {
          AddressFamily = lib.mkOption {
            type = lib.types.enum [
              "any"
              "inet"
              "inet6"
            ];
            default = "any";
            description = ''
              Specifies which address family should be used by {manpage}`sshd(8)`.
            '';
          };

          Banner = lib.mkOption {
            type = lib.types.either (lib.types.enum [ "none" ]) lib.types.path;
            default = "none";
            description = ''
              The contents of the specified file are sent to the remote user before authentication is
              allowed. If the argument is `none` then no banner is displayed.
            '';
          };

          HostKey = lib.mkOption {
            type = with lib.types; listOf path;
            default = [ ];
            description = ''
              Specifies a file containing a private host key used by {manpage}`sshd(8)`.
            '';
          };

          LogLevel = lib.mkOption {
            type = lib.types.enum [
              "QUIET"
              "FATAL"
              "ERROR"
              "INFO"
              "VERBOSE"
              "DEBUG"
              "DEBUG1"
              "DEBUG2"
              "DEBUG3"
            ];
            default = "INFO"; # upstream default
            description = ''
              Gives the verbosity level that is used when logging messages from {manpage}`sshd(8)`. Logging with a `DEBUG` level
              violates the privacy of users and is not recommended.
            '';
          };

          UsePAM = lib.mkEnableOption "PAM authentication" // {
            default = true;
          };

          PasswordAuthentication = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = ''
              Specifies whether password authentication is allowed.
            '';
          };

          PermitRootLogin = lib.mkOption {
            default = "prohibit-password";
            type = lib.types.enum [
              "yes"
              "without-password"
              "prohibit-password"
              "forced-commands-only"
              "no"
            ];
            description = ''
              Whether the root user can login using ssh.
            '';
          };

          ListenAddress = lib.mkOption {
            type = with lib.types; coercedTo str lib.singleton (listOf str);
            default = [ ];
            description = ''
              Specifies the local addresses {manpage}`sshd(8)` should listen on.
            '';
          };

          Port = lib.mkOption {
            # type = with lib.types; coercedTo port lib.singleton (listOf port);
            type = with lib.types; listOf port;
            default = [ 22 ];
            description = ''
              Specifies the port number that {manpage}`sshd(8)` listens on.
            '';
          };

          KbdInteractiveAuthentication = lib.mkOption {
            type = lib.types.bool;
            default = cfg.settings.PasswordAuthentication;
            defaultText = lib.literalExpression "config.services.openssh.settings.PasswordAuthentication";
            description = ''
              Specifies whether keyboard-interactive authentication is allowed.
            '';
          };

          KexAlgorithms = lib.mkOption {
            type = with lib.types; listOf str;
            default = [
              "sntrup761x25519-sha512@openssh.com"
              "curve25519-sha256"
              "curve25519-sha256@libssh.org"
              "diffie-hellman-group-exchange-sha256"
            ];
            description = ''
              Allowed key exchange algorithms

              Uses the lower bound recommended in both
              <https://stribika.github.io/2015/01/04/secure-secure-shell.html>
              and
              <https://infosec.mozilla.org/guidelines/openssh#modern-openssh-67>
            '';
          };
          Macs = lib.mkOption {
            type = with lib.types; listOf str;
            default = [
              "hmac-sha2-512-etm@openssh.com"
              "hmac-sha2-256-etm@openssh.com"
              "umac-128-etm@openssh.com"
            ];
            description = ''
              Allowed MACs

              Defaults to recommended settings from both
              <https://stribika.github.io/2015/01/04/secure-secure-shell.html>
              and
              <https://infosec.mozilla.org/guidelines/openssh#modern-openssh-67>
            '';
          };
          StrictModes = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = ''
              Whether sshd should check file modes and ownership of directories
            '';
          };
          Ciphers = lib.mkOption {
            type = with lib.types; listOf str;
            default = [
              "chacha20-poly1305@openssh.com"
              "aes256-gcm@openssh.com"
              "aes128-gcm@openssh.com"
              "aes256-ctr"
              "aes192-ctr"
              "aes128-ctr"
            ];
            description = ''
              Allowed ciphers

              Defaults to recommended settings from both
              <https://stribika.github.io/2015/01/04/secure-secure-shell.html>
              and
              <https://infosec.mozilla.org/guidelines/openssh#modern-openssh-67>
            '';
          };
        };
      };
      default = { };
      description = ''
        `openssh` configuration. See {manpage}`sshd_config(5)`
        for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.openssh.sftp.executable = lib.mkDefault "${cfg.package}/libexec/sftp-server";
    services.openssh.settings = {
      # TODO: fixup host key generation
      HostKey = [ "/var/lib/sshd/ssh_host_ed25519_key" ];

      "Subsystem sftp" =
        lib.mkIf cfg.sftp.enable "${cfg.sftp.executable} ${lib.concatStringsSep " " cfg.sftp.flags}";
    };

    finit.tasks.ssh-keygen = {
      description = "generate ssh host keys";
      log = { };
      command = pkgs.writeShellScript "ssh-keygen.sh" ''
        key=/var/lib/sshd/ssh_host_ed25519_key
        if ! [ -s "$key" ]; then
          # A power loss after key generation can leave empty key files.
          # `ssh-keygen` then asks to overwrite them and fails.
          ${config.programs.coreutils.package}/bin/rm -f "$key" "$key.pub"
          ${cfg.package}/bin/ssh-keygen -t ed25519 -f "$key" -N ""
          ${config.programs.coreutils.package}/bin/sync "$key" "$key.pub"
        fi
      '';
    };

    finit.services.sshd = {
      description = "openssh daemon";
      conditions = [
        "net/lo/up"
        "service/syslogd/ready"
        "task/ssh-keygen/success"
      ];
      notify = "pid";
      command = "${cfg.package}/bin/sshd -D -f /etc/ssh/sshd_config";
      cgroup.user = { };

      reload-triggers = [
        config.environment.etc."ssh/sshd_config".source
      ];
    };

    environment.etc."ssh/sshd_config".source = configFile;

    security.pam.services.sshd = lib.mkIf cfg.settings.UsePAM {
      rules =
        let
          inherit (config.security.pam) defaultRules;
        in
        lib.mkMerge [
          defaultRules
          {
            account.unix.settings.debug = true;

            auth = {
              unix.settings.debug = true;
              deny.settings.debug = true;
            };

            password.unix.settings.debug = true;

            session = {
              env.settings.debug = true;
              unix.settings.debug = true;
              rundir = lib.mkIf (session_rundir != null) {
                order = defaultRules.session.unix.order + 50;
                control = "optional";
                modulePath = session_rundir;
              };
              loginuid = {
                order = defaultRules.session.unix.order + 100;
                control = "required";
                modulePath = "pam_loginuid.so";
                settings.debug = true;
              };
              limits = {
                order = defaultRules.session.unix.order + 2000;
                control = "required";
                modulePath = "pam_limits.so";
              };
            };
          }
        ];
    };

    # TODO: move this into programs.ssh maybe?
    environment.systemPackages = [
      cfg.package
    ];

    finit.tmpfiles.rules = [
      "d /var/lib/sshd 0755"
    ];

    users.users.sshd = {
      group = "sshd";
      description = "SSH privilege separation user";
    };

    users.groups = {
      sshd = { };
    };
  };
}
