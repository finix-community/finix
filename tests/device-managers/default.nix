# Device-manager test suite entry point
{
  pkgs ?
    let
      sources = import ../../lon.nix;
    in
    import sources.nixpkgs { },
  callTest ? null,
}:
let
  inherit (pkgs) lib;
  testLib = import ../lib { inherit lib pkgs; };
  runTest =
    if callTest != null then
      callTest
    else
      (file: testLib.mkTest ((import file) { inherit pkgs; }));
in
{
  mdevd = runTest ./mdevd.nix;
  eudev = runTest ./eudev.nix;
  keventd = runTest ./keventd.nix;
  gardendevd = runTest ./gardendevd.nix;
}
