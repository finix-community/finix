{
  config,
  lib,
  utils,
  ...
}:
let
  cfg = config.boot.initrd;
  targetRoot = "/sysroot";

  # overlay options are paths relative to the final root in stage 2, but the initrd mounts them under /sysroot
  overlayOptionKeys = [
    "lowerdir"
    "upperdir"
    "workdir"
  ];

  # Stage 2 uses paths relative to /, stage 1 mounts them under /sysroot.
  # lowerdir may hold several colon-separated paths:
  #   lowerdir=/a:/b -> lowerdir=/sysroot/a:/sysroot/b
  prefixOverlayOption =
    option:
    let
      key = lib.findFirst (k: lib.hasPrefix (k + "=") option) null overlayOptionKeys;
      value = if key == null then option else lib.removePrefix (key + "=") option;
      paths = map (path: "${targetRoot}${path}") (lib.splitString ":" value);
    in
    if key == null then option else "${key}=${lib.concatStringsSep ":" paths}";

  isBind = fs: lib.elem "bind" fs.options;
  isLoop = fs: lib.elem "loop" fs.options;
  isZfs = fs: fs.fsType == "zfs";
  isSpecial =
    fs:
    lib.elem fs.fsType [
      "proc"
      "sysfs"
      "tmpfs"
      "ramfs"
      "devtmpfs"
      "devpts"
    ];
  isPseudo =
    fs:
    lib.elem fs.fsType [
      "luks"
      "lvm"
    ];

  needsWaitDev =
    fs:
    !(isBind fs)
    && !(isLoop fs)
    && !(isSpecial fs)
    && !(isZfs fs)
    && fs.device != null
    && lib.hasPrefix "/" fs.device;

  poolOf = fs: lib.head (lib.splitString "/" fs.device);

  # "/nix" precedes "/nix/store" but not "/nixos"; "/" precedes everything
  pathIsPrefix = a: b: a == b || a == "/" || lib.hasPrefix (a + "/") b;

  mountable = lib.filter (fs: fs.neededForBoot && !(isPseudo fs)) (lib.attrValues config.fileSystems);

  # a bind or loop mount's source must be mounted before the mount itself
  parentPaths =
    fs: fs.depends ++ lib.optional (isBind fs) fs.device ++ lib.optional (isLoop fs) fs.device;

  parentConditions =
    fs:
    let
      isParent =
        p:
        p.mountPoint != fs.mountPoint
        && (
          pathIsPrefix p.mountPoint fs.mountPoint || lib.any (pathIsPrefix p.mountPoint) (parentPaths fs)
        );
    in
    map (p: "task/mount-${utils.escapePath p.mountPoint}/success") (lib.filter isParent mountable);

  readinessConditions =
    fs:
    if isZfs fs then
      [ "task/zpool-import-${utils.escapePath (poolOf fs)}/success" ]
    else if needsWaitDev fs then
      [ "task/wait-dev-${utils.escapePath fs.mountPoint}/success" ]
    else
      [ ];

  deviceConditions =
    lib.optionals config.services.mdevd.enable [ "run/coldplug/success" ]
    ++ lib.optionals config.services.mdev.enable [ "run/coldplug/success" ]
    ++ lib.optionals config.services.gardendevd.enable [ "run/gardendevctl:2/success" ]
    ++ lib.optionals config.services.udev.enable [ "run/udevadm:5/success" ]
    ++ lib.optionals config.services.keventd.enable [ "service/keventd/ready" ];

  names = map (fs: utils.escapePath fs.mountPoint) mountable;

  waitDevs = lib.filter (fs: needsWaitDev fs && (fs.neededForBoot || isPseudo fs)) (
    lib.attrValues config.fileSystems
  );
  waitDevName = fs: utils.escapePath (if isPseudo fs then fs.device else fs.mountPoint);

  # The `luks` task creates /dev/mapper/<name> only after the passphrase prompt.
  # Start the device wait of a filesystem on such a device after that task, so
  # that the time to type the passphrase does not count against its timeout.
  luksMappers = lib.mapAttrsToList (name: _: "/dev/mapper/${name}") (
    lib.filterAttrs (_: fs: fs.fsType == "luks") config.fileSystems
  );
  producerConditions =
    fs:
    lib.optional (
      cfg.supportedFilesystems.luks.enable && !(isPseudo fs) && lib.elem fs.device luksMappers
    ) "task/luks/success";
in
{
  config = {
    boot.initrd.finit.tasks = lib.mkMerge [
      (lib.genAttrs' waitDevs (
        fs:
        lib.nameValuePair "wait-dev-${waitDevName fs}" {
          conditions = deviceConditions ++ producerConditions fs;
          script = ''
            # 90s total timeout, polled every 0.1s (busybox sleep supports fractional)
            tries=900
            i=0
            while [ "$i" -lt "$tries" ]; do
              if [ -e "${fs.device}" ]; then
                exit 0
              fi
              i=$((i + 1))
              sleep 0.1
            done

            printf 'finix-wait-dev: %s did not appear after 90s\n' "${fs.device}" >&2
            exit 1
          '';
        }
      ))
      (lib.genAttrs' mountable (
        fs:
        lib.nameValuePair "mount-${utils.escapePath fs.mountPoint}" {
          conditions = readinessConditions fs ++ parentConditions fs;
          command =
            let
              options = if fs.fsType == "overlay" then map prefixOverlayOption fs.options else fs.options;
              opts = lib.concatStringsSep "," (options ++ [ "X-mount.mkdir" ]);
            in
            if isBind fs then
              "mount -o ${opts} ${targetRoot}${fs.device} ${targetRoot}${fs.mountPoint}"
            else if isLoop fs then
              "mount -t ${fs.fsType} -o ${opts} ${targetRoot}${fs.device} ${targetRoot}${fs.mountPoint}"
            else
              "mount -t ${fs.fsType} -o ${opts} ${fs.device} ${targetRoot}${fs.mountPoint}";
        }
      ))
      (lib.mkIf (cfg.fileSystemImportCommands != "") {
        fs-import = {
          conditions = deviceConditions;
          tty = "@console";
          script = cfg.fileSystemImportCommands;
        };
      })
    ];

    assertions = [
      {
        assertion = lib.length names == lib.length (lib.unique names);
        message = "boot.initrd: neededForBoot filesystems collide after escaping to finit stanza names";
      }
    ];
  };
}
