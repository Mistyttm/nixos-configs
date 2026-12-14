{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage (finalAttrs: {
  pname = "mistyttm-site";
  version = "0-unstable-2024-08-29";

  src = fetchFromGitHub {
    owner = "Mistyttm";
    repo = "mistyttmpersonalsite";
    rev = "bea2139bd6531d366df4ef60c15fa84ad439564a";
    hash = "sha256-AouxJ68ErPWz3PKuKcCdC41yEb7h8MLGA5CPyH6nYZg=";
  };

  npmDepsHash = "sha256-Y8Sn/h9+mhNpu0fSsrcf1d8eyufiXnU2eeowHkB2FAI=";

  npmBuildScript = "build";

  installPhase = ''
    runHook preInstall
    cp -r dist $out
    runHook postInstall
  '';

  meta = {
    description = "Static build of ${finalAttrs.src.repo}";
    homepage = "https://github.com/Mistyttm/mistyttmpersonalsite";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
})
