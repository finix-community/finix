{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.programs.shadow;

  format = pkgs.formats.keyValue {
    mkKeyValue = lib.generators.mkKeyValueDefault { } " ";
  };

  encryptMethod = lib.toLower cfg.settings.ENCRYPT_METHOD;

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
  options.programs.shadow = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to enable [shadow](${pkgs.shadow.meta.homepage}).

        ::: {.warning}
        The `shadow` authentication suite provides critical programs such as `su`, `login`, `passwd`.
        :::
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.shadow;
      defaultText = lib.literalExpression "pkgs.shadow";
      description = ''
        The package to use for `shadow`.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.submodule {
        freeformType = format.type;

        options = {
          DEFAULT_HOME = lib.mkOption {
            type = lib.types.enum [
              "yes"
              "no"
            ];
            default = "yes";
            description = "Indicate if login is allowed if we can't cd to the home directory.";
          };

          ENCRYPT_METHOD = lib.mkOption {
            type = lib.types.enum [
              "YESCRYPT"
              "SHA512"
              "SHA256"
              "MD5"
              "DES"
            ];
            # The default crypt() method, keep in sync with the PAM default
            default = "YESCRYPT";
            description = "This defines the system default encryption algorithm for encrypting passwords.";
          };

          SYS_UID_MIN = lib.mkOption {
            type = lib.types.int;
            default = 400;
            description = "Range of user IDs used for the creation of system users by useradd or newusers.";
          };

          SYS_UID_MAX = lib.mkOption {
            type = lib.types.int;
            default = 999;
            description = "Range of user IDs used for the creation of system users by useradd or newusers.";
          };

          UID_MIN = lib.mkOption {
            type = lib.types.int;
            default = 1000;
            description = "Range of user IDs used for the creation of regular users by useradd or newusers.";
          };

          UID_MAX = lib.mkOption {
            type = lib.types.int;
            default = 29999;
            description = "Range of user IDs used for the creation of regular users by useradd or newusers.";
          };

          SYS_GID_MIN = lib.mkOption {
            type = lib.types.int;
            default = 400;
            description = "Range of group IDs used for the creation of system groups by useradd, groupadd, or newusers";
          };

          SYS_GID_MAX = lib.mkOption {
            type = lib.types.int;
            default = 999;
            description = "Range of group IDs used for the creation of system groups by useradd, groupadd, or newusers";
          };

          GID_MIN = lib.mkOption {
            type = lib.types.int;
            default = 1000;
            description = "Range of group IDs used for the creation of regular groups by useradd, groupadd, or newusers.";
          };

          GID_MAX = lib.mkOption {
            type = lib.types.int;
            default = 29999;
            description = "Range of group IDs used for the creation of regular groups by useradd, groupadd, or newusers.";
          };

          TTYGROUP = lib.mkOption {
            type = lib.types.str;
            default = "tty";
            description = ''
              The terminal permissions: the login tty will be owned by the TTYGROUP group,
              and the permissions will be set to TTYPERM.
            '';
          };

          TTYPERM = lib.mkOption {
            type = lib.types.str;
            default = "0620";
            description = ''
              The terminal permissions: the login tty will be owned by the TTYGROUP group,
              and the permissions will be set to TTYPERM.
            '';
          };

          # Ensure privacy for newly created home directories.
          UMASK = lib.mkOption {
            type = lib.types.str;
            default = "077";
            description = "The file mode creation mask is initialized to this value.";
          };
        };
      };
      default = { };
      description = ''
        `shadow` configuration. See {manpage}`login.defs(5)`
        for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.etc."security/limits.conf".text = lib.mkDefault "";
    environment.etc."login.defs".source = format.generate "login.defs" cfg.settings;

    security.pam.defaultRules.password.unix.settings = lib.genAttrs [
      "yescrypt"
      "sha512"
      "sha256"
      "md5"
    ] (method: method == encryptMethod);

    security.pam.services.login.rules =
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
            limits = {
              order = defaultRules.session.unix.order + 200;
              control = "required";
              modulePath = "pam_limits.so";
              settings.conf = "/etc/security/limits.conf";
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

    security.pam.services.su.rules =
      let
        inherit (config.security.pam) defaultRules;
      in
      lib.mkMerge [
        defaultRules
        {
          auth = {
            rootok = {
              order = defaultRules.auth.unix.order - 1300;
              control = "sufficient";
              modulePath = "pam_rootok.so";
            };
            faillock = {
              order = defaultRules.auth.unix.order - 1100;
              control = "required";
              modulePath = "pam_faillock.so";
            };
          };

          session = {
            limits = {
              order = defaultRules.session.unix.order + 100;
              control = "required";
              modulePath = "pam_limits.so";
            };
            xauth = {
              enable = config.programs.xorg.enable or false;
              order = defaultRules.session.unix.order + 1900;
              control = "optional";
              modulePath = "pam_xauth.so";
              settings = {
                systemuser = 99;
                xauthpath = "${pkgs.xauth}/bin/xauth";
              };
            };
          };
        }
      ];

    security.pam.services.passwd.rules = config.security.pam.defaultRules;

    security.wrappers =
      let
        mkSetuidRoot = source: {
          setuid = true;
          owner = "root";
          group = "root";
          inherit source;
        };
      in
      {
        su = mkSetuidRoot "${cfg.package.su}/bin/su";
        sg = mkSetuidRoot "${cfg.package.out}/bin/sg";
        newgrp = mkSetuidRoot "${cfg.package.out}/bin/newgrp";
        newuidmap = {
          owner = config.users.users.root.name;
          group = config.users.groups.root.name;
          source = "${cfg.package.out}/bin/newuidmap";
          capabilities = "cap_setuid+ep";
        };
        newgidmap = {
          owner = config.users.users.root.name;
          group = config.users.groups.root.name;
          source = "${cfg.package.out}/bin/newgidmap";
          capabilities = "cap_setgid+ep";
        };
      }
      //
        lib.optionalAttrs true # config.users.mutableUsers
          {
            # chsh = mkSetuidRoot "${cfg.package.out}/bin/chsh";
            passwd = mkSetuidRoot "${cfg.package.out}/bin/passwd";
          };
  };
}
