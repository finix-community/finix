# Internal library functions for hardware.facter modules
# Eventually we can think about moving this under lib/
# These are facter-specific helpers for querying nixos-facter reports
lib:
let
  # Query if a facter report contains a CPU with the given vendor name
  hasCpu =
    name:
    {
      hardware ? { },
      ...
    }:
    lib.any (
      {
        vendor_name ? null,
        ...
      }:
      vendor_name == name
    ) (hardware.cpu or [ ]);

  # Query if any CPU in the facter report advertises a given feature flag
  hasCPUFeature =
    feature:
    {
      hardware ? { },
      ...
    }:
    lib.any (
      {
        features ? [ ],
        ...
      }:
      lib.elem feature features
    ) (hardware.cpu or [ ]);

  # Extract all driver_modules from a list of hardware entries
  collectDrivers = list: lib.concatMap (entry: entry.driver_modules or [ ]) list;
in
{
  inherit
    hasCpu
    hasCPUFeature
    collectDrivers
    ;

  hasAmdCpu = hasCpu "AuthenticAMD";
  hasIntelCpu = hasCpu "GenuineIntel";
}
