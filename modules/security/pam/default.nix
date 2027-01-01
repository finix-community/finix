{
  config,
  pkgs,
  lib,
  ...
}:
let
  mkRulesTypeOption =
    scope: type:
    lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              name = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = ''
                  Name of this rule.
                '';
                internal = true;
              };

              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = ''
                  Whether this rule is added to the PAM service config file.
                '';
              };

              order = lib.mkOption {
                type = lib.types.int;
                description = ''
                  Order of this rule in the service file. Rules are arranged in
                  ascending order of this value.

                  Two enabled rules of the same type in one service must not
                  share an `order`; evaluation fails with an error naming both
                  rules.

                  ::: {.warning}
                  The `order` values for the built-in rules are subject to change.
                  If you assign a constant value to this option, a system update
                  could silently reorder your rule. You could be locked out of your
                  system, or your system could be left wide open. When using this
                  option, set it to a relative offset from another rule's `order`
                  value:

                  ```nix
                  {
                    security.pam.services.login.rules.auth.foo.order =
                      config.security.pam.services.login.rules.auth.unix.order + 10;
                  }
                  ```

                  A relative offset can still collide if another rule moves to
                  the same value; the resulting error tells you which rules to
                  separate.
                  :::
                '';
              };

              control = lib.mkOption {
                type = lib.types.str;
                description = ''
                  Indicates the behavior of the PAM-API should the module fail to
                  succeed in its authentication task. See `control` in
                  {manpage}`pam.conf(5)` for details.
                '';
              };

              modulePath = lib.mkOption {
                type = lib.types.str;
                description = ''
                  Either the full filename of the PAM to be used by the application
                  (it begins with a '/'), or a relative pathname from the default
                  module location. See `module-path` in {manpage}`pam.conf(5)` for
                  details.
                '';
              };

              args = lib.mkOption {
                type = with lib.types; listOf str;
                default = [ ];
                description = ''
                  Tokens that can be used to modify the specific behavior of the
                  given PAM. Such arguments will be documented for each individual
                  module. See `module-arguments` in {manpage}`pam.conf(5)` for
                  details.

                  Escaping rules for spaces and square brackets are automatically
                  applied.

                  These are rendered after the arguments generated from
                  {option}`settings`. It's recommended to use the
                  {option}`settings` option whenever possible so that arguments
                  can be overridden.
                '';
              };

              settings = lib.mkOption {
                type =
                  with lib.types;
                  attrsOf (
                    nullOr (oneOf [
                      bool
                      str
                      int
                      pathInStore
                    ])
                  );
                default = { };
                description = ''
                  Settings to add as `module-arguments`.

                  Boolean values render just the key if true, and nothing if false.
                  Null values are ignored.
                  All other values are rendered as key-value pairs.
                '';
              };
            };
          }
        )
      );
      default = { };
      description = ''
        PAM `${type}` rules ${scope}.

        Attribute keys are the name of each rule.
      '';
    };

  ruleTypes = [
    "account"
    "auth"
    "password"
    "session"
  ];

  mkRulesType =
    scope:
    lib.types.submodule {
      options = lib.genAttrs ruleTypes (mkRulesTypeOption scope);
    };

  # Every group a service can merge into its rules. Each one always exists
  # and is empty unless some module contributes rules to it.
  groupDescriptions = {
    default = "The baseline rules every service is expected to build on: `pam_unix`, `pam_env` and a final `pam_deny`.";
    fingerprint = "Fingerprint authentication.";
  };

  pamOpts =
    { name, config, ... }:
    {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to enable this PAM service.";
        };

        name = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = "Name of the PAM service.";
        };

        rules = lib.mkOption {
          description = ''
            PAM rules for this service.
          '';
          type = mkRulesType "for this service";
        };

        orderedRules = lib.mkOption {
          type = with lib.types; attrsOf (listOf raw);
          internal = true;
          readOnly = true;
          description = ''
            The enabled {option}`rules` of this service for each rule type,
            sorted by `order`. Two enabled rules of the same type with the
            same `order` is an error.

            Use this to inspect the final order of the rules:

            ```
            nix-repl> map (r: "''${r.name} ''${toString r.order}") config.security.pam.services.login.orderedRules.auth
            ```
          '';
        };

        text = lib.mkOption {
          type = lib.types.lines;
          description = "Contents of the PAM service file.";
        };
      };

      config = {
        # Filter on `enable` before sorting: a rule defined only as
        # `enable = false` (e.g. disabling a default rule that isn't present)
        # has no `order`/`control`/`modulePath`, and must never be read further.
        orderedRules = lib.genAttrs ruleTypes (
          type:
          lib.sort (
            a: b:
            if a.order == b.order then
              throw "security.pam.services.${config.name}: ${type} rules `${a.name}` and `${b.name}` have the same order (${toString a.order})"
            else
              a.order < b.order
          ) (lib.filter (rule: rule.enable) (lib.attrValues config.rules.${type}))
        );

        text =
          let
            # formats an attrset of settings as args for use as `module-arguments`
            settingsToArgs =
              settings:
              lib.concatLists (
                lib.flip lib.mapAttrsToList settings (
                  name: value:
                  if lib.isBool value then
                    lib.optional value name
                  else
                    lib.optional (value != null) "${name}=${toString value}"
                )
              );

            # Args containing spaces are wrapped in [] with any ] escaped, see pam.conf(5).
            formatRules =
              type:
              lib.concatMapStringsSep "\n" (
                rule:
                lib.concatStringsSep " " (
                  [
                    type
                    rule.control
                    rule.modulePath
                  ]
                  ++ map (
                    arg: if lib.hasInfix " " arg then "[${lib.replaceStrings [ "]" ] [ "\\]" ] arg}]" else arg
                  ) (settingsToArgs rule.settings ++ rule.args)
                )
                + " # ${rule.name} (order ${toString rule.order})"
              ) config.orderedRules.${type};
          in
          lib.mkDefault ''
            # Account management.
            ${formatRules "account"}

            # Authentication management.
            ${formatRules "auth"}

            # Password management.
            ${formatRules "password"}

            # Session management.
            ${formatRules "session"}
          '';
      };
    };

  cfg = config.security.pam;
in
{
  options.security.pam = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.pam;
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };

    services = lib.mkOption {
      type = with lib.types; attrsOf (submodule pamOpts);
      default = { };
    };

    groups = lib.mkOption {
      type = lib.types.submodule {
        options = lib.mapAttrs (
          group: description:
          lib.mkOption {
            type = lib.types.submodule {
              options.rules = lib.mkOption {
                type = mkRulesType "in the `${group}` group";
                default = { };
                description = ''
                  PAM rules in the `${group}` group.
                '';
              };
            };
            default = { };
            inherit description;
          }
        ) groupDescriptions;
      };
      default = { };
      description = ''
        Named groups of PAM rules that services combine into their own
        {option}`security.pam.services.<name>.rules`. Every group always
        exists; it is empty until a module contributes rules to it, so a
        service can list a group whether or not anything populates it.

        Groups do not include each other. A service picks the groups it
        wants and merges them, in full or as a subset:

        ```nix
        {
          security.pam.services.login.rules = lib.mkMerge (
            with config.security.pam.groups; [ default.rules fingerprint.rules ]
          );
          security.pam.services.passwd.rules.auth = {
            inherit (config.security.pam.groups.default.rules.auth) unix deny;
          };
        }
        ```

        Contributing modules should express `order` relative to a rule in
        the `default` group, e.g.
        `config.security.pam.groups.default.rules.auth.unix.order - 10`, so that
        groups can be combined.

        `order` only has to be unique among the rules a service combines.
        If two rules of the same type in the groups a service merges have
        the same `order`, that service fails to evaluate. The error names
        the service, not the contributing modules, so look for the modules
        that define the two named rules.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options =
            let
              optionType =
                with lib.types;
                let
                  atom = oneOf [
                    int
                    str
                    path
                  ];
                in
                nullOr (coercedTo atom lib.singleton (listOf atom));
            in
            {
              default = lib.mkOption {
                type = optionType;
                default = null;
                apply =
                  let
                    toStr = v: if lib.isPath v then "${v}" else toString v;
                  in
                  v: if v == null then null else lib.concatMapStringsSep ":" toStr v;
                description = ''
                  The `DEFAULT` environment variables to be set, unset or modified by {manpage}`pam_env(8)`. See
                  {manpage}`pam_env.conf(5)` for additional details.
                '';
              };

              override = lib.mkOption {
                type = optionType;
                default = null;
                apply =
                  let
                    toStr = v: if lib.isPath v then "${v}" else toString v;
                  in
                  v: if v == null then null else lib.concatMapStringsSep ":" toStr v;
                description = ''
                  The environment variables to be set, unset or modified by {manpage}`pam_env(8)`. See
                  {manpage}`pam_env.conf(5)` for additional details.
                '';
              };
            };
        }
      );
      default = { };
      description = "Set of rules for {manpage}`pam_env(8)`.";
    };
  };

  config = {
    finit.tmpfiles.rules = [
      "d /var/lib/lastlog 0755 - - -"
    ];

    assertions = lib.mapAttrsToList (
      name: service:
      let
        ruleLines = lib.filter (line: line != "" && !lib.hasPrefix "#" line) (
          map lib.trim (lib.splitString "\n" service.text)
        );
      in
      {
        assertion = ruleLines != [ ];
        message = ''
          security.pam.services.${name} has no PAM rules, so /etc/pam.d/${name}
          would be empty and every request to this service would fail.
          Set `security.pam.services.${name}.rules` (e.g. to
          `config.security.pam.groups.default.rules`) or `security.pam.services.${name}.text`,
          or disable the service with `security.pam.services.${name}.enable = false`.
        '';
      }
    ) (lib.filterAttrs (_: service: service.enable) config.security.pam.services);

    environment.etc =
      let
        etcTree = lib.mapAttrs' (
          k: v:
          lib.nameValuePair "pam.d/${k}" {
            inherit (v) text;
          }
        ) (lib.filterAttrs (_: v: v.enable) config.security.pam.services);

        debug = lib.mkIf config.security.pam.debug {
          "pam_debug".text = "";
        };

        pam_env."security/pam_env.conf".text =
          let
            toField = key: val: lib.optionalString (val != null) " ${key}=${val}";
          in
          lib.concatMapAttrsStringSep "\n" (
            var: { default, override }: "${var}${toField "DEFAULT" default}${toField "OVERRIDE" override}"
          ) cfg.environment;
      in
      lib.mkMerge [
        debug
        pam_env
        etcTree
      ];

    security.pam.environment = lib.mapAttrs (_: default: { inherit default; }) {
      PATH = [
        "/etc/profiles/per-user/@{PAM_USER}/bin"
        "/run/current-system/sw/bin"
      ];
      XCURSOR_PATH = [
        "/run/current-system/sw/share/icons"
        "/run/current-system/sw/share/pixmaps"
      ];
      XDG_CONFIG_DIRS = [
        "/etc/xdg"
        "/run/current-system/sw/etc/xdg"
      ];
      XDG_DATA_DIRS = [
        "/run/current-system/sw/share"
        "/etc/profiles/per-user/@{PAM_USER}/share"
      ];
    };

    security.pam.groups.default.rules = {
      account.unix = {
        order = 10900;
        control = "required";
        modulePath = "pam_unix.so";
      };

      auth.unix = {
        order = 11500;
        control = "sufficient";
        modulePath = "pam_unix.so";
        settings = {
          likeauth = true;
          try_first_pass = true;
        };
      };

      auth.deny = {
        order = 12300;
        control = "required";
        modulePath = "pam_deny.so";
      };

      password.unix = {
        order = 10200;
        control = "sufficient";
        modulePath = "pam_unix.so";
        settings = {
          nullok = true;
          yescrypt = lib.mkDefault true;
        };
      };

      session.env = {
        order = 10100;
        control = "required";
        modulePath = "pam_env.so";
        settings = {
          conffile = "/etc/security/pam_env.conf";
          readenv = 0;
        };
      };

      session.unix = {
        order = 10200;
        control = "required";
        modulePath = "pam_unix.so";
      };
    };

    security.pam.services.other = {
      text = ''
        auth     required pam_warn.so
        auth     required pam_deny.so
        account  required pam_warn.so
        account  required pam_deny.so
        password required pam_warn.so
        password required pam_deny.so
        session  required pam_warn.so
        session  required pam_deny.so
      '';
    };

    security.wrappers = {
      unix_chkpwd = {
        setuid = true;
        owner = "root";
        group = "root";
        source = "${cfg.package}/bin/unix_chkpwd";
      };
    };
  };
}
