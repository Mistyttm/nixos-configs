{
  lib,
  buildGoModule,
  fetchFromForgejo,
}:
buildGoModule (finalAttrs: {
  pname = "exowodus";
  # v0.0.3 predates the bridge (appservice) migration fixes; track main.
  version = "0.0.3-unstable-2026-12-03";

  src = fetchFromForgejo {
    domain = "git.ow-ops.eu";
    owner = "ow-ops";
    repo = "exowodus";
    rev = "f59a48c00a03ecf2adaf437dea066a567c20bcfa";
    hash = "sha256-LnLnuiQdVxT91h5rIyzAsf7gYiKqvf0A+LEnDX1seSc=";
  };

  vendorHash = "sha256-zYXy4Lci+HjGuqa1rGQnwuRhpPWw7ICW8wg8IAPIYWY=";

  # e2e tests need Docker and the `e2e` build tag.
  excludedPackages = ["e2e"];

  env.CGO_ENABLED = 0;

  ldflags = ["-s" "-w"];

  meta = {
    description = "Migrate a Matrix homeserver from Synapse or Tuwunel to Continuwuity";
    homepage = "https://git.ow-ops.eu/ow-ops/exowodus";
    license = lib.licenses.asl20;
    platforms = lib.platforms.unix;
    mainProgram = finalAttrs.pname;
  };
})
