# finix test driver - extends nixos test driver with FinitMachine support
{ pkgs }:

let
  nixosTestDriver = pkgs.python314Packages.callPackage (pkgs.path + "/nixos/lib/test-driver") {
    nixosTests = { }; # stub, only used for passthru.tests
  };
in
nixosTestDriver.overrideAttrs (old: {
  pname = "finix-test-driver";

  postPatch = (old.postPatch or "") + ''
        cp ${./finit_machine.py} test_driver/finit_machine.py
        cp ${./qmp_adapter.py} test_driver/finit_qmp.py
        substituteInPlace test_driver/driver.py \
          --replace-fail '    QemuMachine,' '    # QemuMachine is provided by finit_machine below' \
          --replace-fail 'from test_driver.logger import AbstractLogger' \
            'from test_driver.finit_machine import FinitMachine as QemuMachine
    from test_driver.logger import AbstractLogger'
        substituteInPlace test_driver/machine/__init__.py \
          --replace-fail 'from test_driver.errors import MachineError, RequestedAssertionFailed' \
            'from test_driver.errors import MachineError, RequestedAssertionFailed
    from test_driver.finit_qmp import FinitQMPSession' \
          --replace-fail 'self.qmp_client = QMPSession.from_path(self.qmp_path)' \
            'self.qmp_client = FinitQMPSession.from_path(self.qmp_path)' \
          --replace-fail '    qmp_client: QMPSession | None' \
            '    qmp_client: FinitQMPSession | None'
        grep -v '^from test_driver.machine.qmp import QMPSession$' \
          test_driver/machine/__init__.py > machine_init.tmp
        mv machine_init.tmp test_driver/machine/__init__.py
  '';
})
