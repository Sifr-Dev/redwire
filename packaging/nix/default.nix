{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "redwire";
  version = "0.1.1";

  src = fetchFromGitHub {
    owner = "Sifr-Dev";
    repo = "redwire";
    tag = "v${version}";
    # NAR hash of the v0.1.1 tag tree. The tarball itself is
    # fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b.
    hash = "sha256-nHoZUptwW2ZxM54T9k2oZhP+w5SYS74iZY5HkG7qnTE=";
  };

  # cmd/redwire imports only the standard library and go.mod has no
  # requirements. A build with a pinned vendor hash failed with "go: no
  # dependencies to vendor" and "vendor folder is empty, please set
  # 'vendorHash = null;'", which is what nixpkgs requires when there is
  # nothing to vendor. Switching back to a hash is the first thing to do if
  # go.mod ever gains a requirement.
  vendorHash = null;

  subPackages = [ "cmd/redwire" ];

  ldflags = [
    "-s"
    "-w"
  ];

  doCheck = true;

  # buildGoModule's default check only walks the `subPackages` list, which is
  # the command package. Run the whole module so the resp, server and store
  # suites are part of the build.
  checkPhase = ''
    runHook preCheck
    go test ./...
    runHook postCheck
  '';

  meta = {
    description = "Bounded RESP2 key-value server and command line client";
    homepage = "https://github.com/Sifr-Dev/redwire";
    license = lib.licenses.mit;
    mainProgram = "redwire";
    platforms = lib.platforms.linux;
    maintainers = with lib.maintainers; [ ];
  };
}
