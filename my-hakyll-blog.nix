{
  mkDerivation,
  base,
  blaze-html,
  containers,
  filepath,
  hakyll,
  lib,
  time,
}:
mkDerivation {
  pname = "my-hakyll-blog";
  version = "0.1.0.0";
  src = ./.;
  isLibrary = false;
  isExecutable = true;
  executableHaskellDepends = [
    base
    blaze-html
    containers
    filepath
    hakyll
    time
  ];
  license = lib.licenses.bsd3;
}
