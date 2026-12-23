- `providers.` namespace is a mechanism to abstract software implementations from high level concepts
- `providers.scheduler` - a high level abstraction over `cron` (`fcron`, `mcron`, `jobber`, `systemd.timers`, etc...), for example:

```
  providers.scheduler.tasks = {
    logrotate = {
      interval = "hourly";
      command = "${cfg.package}/bin/logrotate ${configFile}";
    };
  };
```

- `providers.privileges` - a high level abstraction over `sudo` (`sudo-rs`, `doas`, `please`, etc...), for example:

```
  providers.privileges.rules = [
    { command = "/run/current-system/sw/bin/reboot";
      groups = [ "automation" ];
    }
  ];
```

- `providers.devices` - a high level abstraction over `udev` (`keventd`, `mdevd`, `gardendevd`, etc...), for example:

```
  package = pkgs.networkmanager.override {
    udev = config.providers.devices.libudev.package;
  };

  providers.devices.udev.packages = [ pkgs.libmtp.out ];
  providers.devices.mdev.rules = ''
      snd/.*  root:audio 0660
  '';

  finit.services.syslogd.conditions = config.providers.devices.conditions.settled;
```
