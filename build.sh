#!/bin/bash
# Builds the MilvagoOS install medium. Runs inside a privileged debian:trixie
# container (see build.ps1). /src = this folder (read-only), /out = ISO
# destination, /work = Docker volume (debootstrap needs a real Linux
# filesystem, and the volume keeps live-build's package cache between builds).
set -euo pipefail

apt-get update -qq
# curl: rtk's package (below). librsvg2-bin: the boot menus' picture (0600 hook).
apt-get install -y -qq live-build curl ca-certificates librsvg2-bin >/dev/null

cd /work
if [ -d config ]; then lb clean; fi   # keeps cache/, drops the previous chroot and image
rm -rf config
cp -r /src/config config
# Text files are edited on Windows: drop the CRs. grep -I skips binary files
# (fonts, PNG icons), which a blind sed would corrupt.
{ grep -rIlZ $'\r' config || true; } | xargs -0 -r sed -i 's/\r$//'   # grep fails when there is none
chmod +x config/hooks/normal/*

# The version shown by "About": the day the image was built.
date -u +%Y.%m.%d > config/includes.chroot/usr/share/milvagoos/version

# The glass effect is a plugin of the compositor, built here and never in the
# image: Debian's own blur plugin plus glass/glass.patch (glass/build.sh).
# Kept between builds while neither that code nor Debian's compositor changes.
glass=/work/glass-$(cat /src/glass/build.sh /src/glass/glass.patch | sha256sum | cut -c1-16)-$(apt-cache policy wayfire | sed -n 's/ *Candidate: //p').so
if [ ! -s "$glass" ]; then
    rm -f /work/glass-*.so
    mkdir -p /tmp/glass
    for f in build.sh glass.patch; do tr -d '\r' < "/src/glass/$f" > "/tmp/glass/$f"; done
    sh /tmp/glass/build.sh "$glass.new"
    mv "$glass.new" "$glass"
fi
install -D -m 644 "$glass" config/includes.chroot/usr/lib/x86_64-linux-gnu/wayfire/libmilvagoos-glass.so
# The dock (dock/milvagoos-dock.c): built here too, kept while its code does
# not change.
dock=/work/dock-$(cat /src/dock/build.sh /src/dock/milvagoos-dock.c | sha256sum | cut -c1-16)
if [ ! -s "$dock" ]; then
    rm -f /work/dock-*
    mkdir -p /tmp/dock
    for f in build.sh milvagoos-dock.c; do tr -d '\r' < "/src/dock/$f" > "/tmp/dock/$f"; done
    sh /tmp/dock/build.sh "$dock.new"
    mv "$dock.new" "$dock"
fi
install -D -m 755 "$dock" config/includes.chroot/usr/local/bin/milvagoos-dock
# Company accounts (milvagoos-install --identity): the sign-in screen, which is
# Debian's gtkgreet plus identity/greeter.patch, and the sign-in service,
# Himmelblau, which Debian does not have. Both built here, never in the image
# (identity/greeter.sh, identity/himmelblau.sh, which say what they pin), and
# kept between builds while their recipes do not change. An install without
# company accounts deletes them (milvagoos-provision).
mkdir -p /tmp/identity
for f in greeter.sh greeter.patch himmelblau.sh; do tr -d '\r' < "/src/identity/$f" > "/tmp/identity/$f"; done
greeter=/work/greeter-$(cat /tmp/identity/greeter.sh /tmp/identity/greeter.patch | sha256sum | cut -c1-16)-$(apt-cache policy gtkgreet | sed -n 's/ *Candidate: //p')
if [ ! -s "$greeter" ] || [ ! -s "$greeter.src" ]; then
    rm -f /work/greeter-*
    sh /tmp/identity/greeter.sh "$greeter.new" "$greeter.src.new"
    mv "$greeter.src.new" "$greeter.src"
    mv "$greeter.new" "$greeter"
fi
install -D -m 755 "$greeter" config/includes.chroot/usr/libexec/milvagoos-greet
himmelblau=/work/himmelblau-$(sha256sum < /tmp/identity/himmelblau.sh | cut -c1-16)
if [ ! -s "$himmelblau/himmelblau-source.tar.xz" ]; then
    rm -rf /work/himmelblau-*
    sh /tmp/identity/himmelblau.sh "$himmelblau.new"   # a quarter of an hour: a Rust program and all it uses
    mv "$himmelblau.new" "$himmelblau"
fi
mkdir -p config/includes.chroot/usr/share/milvagoos/identity
cp "$himmelblau"/*.deb config/includes.chroot/usr/share/milvagoos/identity/
# rtk (https://github.com/rtk-ai/rtk), in every install: it shortens what a
# coding agent's commands print before the model reads it (hooks: Claude Code
# in /etc/claude-code, Codex from its launcher). The Apache-2.0 edition
# (rtk-oss): one static binary, taken from the project's own release and
# installed by the image hook. A release is not signed: it is pinned here by
# its SHA-256, so a new version is a new hash, checked by hand against the
# release's checksums.txt.
rtk=rtk-oss_1.4.0-1_amd64.deb
rtk_sha256=72bd6603a6a94bb97eb92c5185c06b52297e0ef826ffe56b3e9ab32541adc753
[ -s "/work/$rtk" ] || curl -fsSL -o "/work/$rtk" "https://github.com/rtk-ai/rtk/releases/download/v1.4.0/$rtk"
echo "$rtk_sha256  /work/$rtk" | sha256sum -c - || { rm -f "/work/$rtk"; exit 1; }
install -D -m 644 "/work/$rtk" config/includes.chroot/var/tmp/rtk.deb
# The medium starts one thing, the installer (milvagoos-installer.service).
# The installed system gets its own boot line from the installer (grub.cfg).
lb config \
  --distribution trixie \
  --archive-areas "main contrib non-free non-free-firmware" \
  --apt-recommends false \
  --firmware-chroot false \
  --firmware-binary false \
  --memtest none \
  --image-name milvagoos \
  --iso-volume MilvagoOS \
  --iso-application MilvagoOS \
  --bootappend-live "boot=live quiet loglevel=3 milvagoos.install" \
  --source true \
  --source-images iso
# --source: the medium holds GPL programs (kernel, GRUB...), whose sources must
# go with it: live-build fetches the source of every package of the image into
# milvagoos-source.iso. Kept next to the medium wherever it is published,
# with the sources of the two GPL programs built above (end of this file).
# live-build takes the source of each package of the image, not the sources a
# package was also built from (Debian's Built-Using field): the kernel's own
# package is built from "linux-signed-amd64", which holds signatures, and
# "linux", the kernel's source. Those go in the list it fetches as well.
# ponytail: a patch of live-build, checked below; an option of its own
# upstream is the upgrade.
cat > /tmp/built-using <<'EOF'
dpkg-query --admindir=chroot/var/lib/dpkg -W -f='${Built-Using}\n' | tr ',' '\n' | sed -n 's/^ *\([^ ]*\) (= \(.*\))$/\1=\2/p' >> source-selection.txt
EOF
sed -i '/^mv chroot\/source-selection.txt/r /tmp/built-using' /usr/lib/live/build/source_debian
grep -q Built-Using /usr/lib/live/build/source_debian

lb build

cp milvagoos-amd64.hybrid.iso /out/milvagoos.iso
cp milvagoos-source.iso /out/milvagoos-source.iso
# The two GPL programs built here, not by Debian, so not in milvagoos-source.iso:
# their sources, as their recipes saved them, go next to it.
cp "$greeter.src" /out/gtkgreet-milvagoos-source.tar.xz
cp "$himmelblau/himmelblau-source.tar.xz" /out/himmelblau-source.tar.xz
sources="milvagoos-source.iso gtkgreet-milvagoos-source.tar.xz himmelblau-source.tar.xz"
(cd /out && sha256sum milvagoos.iso $sources > SHA256SUMS && cat SHA256SUMS)
(cd /out && ls -lh milvagoos.iso $sources)
