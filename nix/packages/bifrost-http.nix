{
  pkgs,
  inputs,
  src,
  version,
  bifrost-ui,
}:
let
  lib = pkgs.lib;

  # Bifrost requires Go 1.27 (go.mod/go.work). Force Go 1.27 for buildGoModule.
  buildGoModule = pkgs.callPackage "${inputs.nixpkgs}/pkgs/build-support/go/module.nix" {
    go = pkgs.go_1_27 or pkgs.go;
  };

  # Local replace for framework so our patched framework/plugins/soloader.go
  # (custom .so plugin opt-in + remote download disable) is compiled in instead
  # of the upstream module version pinned in transports/go.mod.
  frameworkLocalReplace = ''
    if [ -f transports/go.mod ]; then
      cat >> transports/go.mod <<'EOF'

    replace github.com/maximhq/bifrost/framework => ../framework
    EOF
      cat framework/go.sum >> transports/go.sum
      sort -u -o transports/go.sum transports/go.sum
    fi
  '';
in
buildGoModule {
  pname = "bifrost-http";
  inherit version;
  inherit src;

  modRoot = "transports";
  subPackages = [ "bifrost-http" ];
  # Moves on transports/go.sum or framework/ changes (due to frameworkLocalReplace).
  vendorHash = "sha256-BO4LTnfwEHOvczjG3Et2BfcmFYnq8FfnZcbzir/rV8g=";

  doCheck = false;

  overrideModAttrs = final: prev: {
    postPatch = (prev.postPatch or "") + frameworkLocalReplace;
  };

  postPatch = frameworkLocalReplace;

  env = {
    CGO_ENABLED = "1";
    GOWORK = "off";
  };

  nativeBuildInputs = with pkgs; [
    pkg-config
    gcc
  ];
  buildInputs = [ pkgs.sqlite ];

  preBuild = ''
    # Provide UI assets for //go:embed all:ui
    rm -rf bifrost-http/ui
    mkdir -p bifrost-http/ui
    if [ -d "${bifrost-ui}/ui" ]; then
      cp -R --no-preserve=mode,ownership,timestamps "${bifrost-ui}/ui/." bifrost-http/ui/
    else
      printf '%s\n' '<!doctype html><meta charset="utf-8"><title>Bifrost</title>' > bifrost-http/ui/index.html
    fi
  '';

  ldflags = [
    "-s"
    "-w"
    "-X main.Version=${version}"
  ];

  meta = {
    mainProgram = "bifrost-http";
    description = "Bifrost HTTP gateway";
    homepage = "https://github.com/maximhq/bifrost";
    license = lib.licenses.asl20;
  };
}