# Builds out\milvagoos.iso (the install medium), out\milvagoos-source.iso (the
# sources of its packages) and out\SHA256SUMS in Docker.
# Privileged because live-build mounts and chroots.
#   .\build.ps1
# Language, keyboard, time zone, assistants and disk are chosen by the person
# who installs, on the installer's screens: nothing to set here.

New-Item -ItemType Directory -Force "$PSScriptRoot\out" | Out-Null
docker run --rm --privileged `
  -v "${PSScriptRoot}:/src:ro" `
  -v "${PSScriptRoot}\out:/out" `
  -v milvagoos-work:/work `
  debian:trixie bash /src/build.sh
