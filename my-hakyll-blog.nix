{
  mkDerivation,
  base,
  blaze-html,
  containers,
  filepath,
  hakyll,
  lib,
  pandoc,
  tasty,
  tasty-hunit,
  time,
}:
mkDerivation {
  pname = "my-hakyll-blog";
  version = "0.1.0.0";
  src = ./.;
  isLibrary = true;
  isExecutable = true;
  libraryHaskellDepends = [
    base
    containers
    filepath
    hakyll
    time
  ];
  executableHaskellDepends = [
    base
    blaze-html
    containers
    filepath
    hakyll
    pandoc
    time
  ];
  testHaskellDepends = [
    base
    containers
    hakyll
    tasty
    tasty-hunit
  ];
  description = "Static site generator for Richard Goulter's blog";
  license = lib.meta.getLicenseFromSpdxId "BSD-3-Clause";
  mainProgram = "my-hakyll-blog";
}
