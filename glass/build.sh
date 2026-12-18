#!/bin/sh
# Builds MilvagoOS's glass effect: a plugin of the compositor (Wayfire). It is
# the compositor's own blur plugin, taken from Debian's signed source package,
# with glass.patch on top (the edge of a translucent surface bends what is
# behind it and catches the light). Usage: build.sh OUT.so
# Runs in the build container, never in the image: the compiler and the
# development files stay out of MilvagoOS.
# ponytail: built against the compositor version Debian ships today, which is
# also the one the image installs. The compositor refuses a plugin built for
# another version (the desktop then starts without blur): rebuild the image
# when Debian moves to a new one.
set -eu
out=$1
here=$(dirname "$(readlink -f "$0")")
sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources
apt-get update -qq
apt-get install -y -qq --no-install-recommends dpkg-dev patch g++ pkg-config wayfire-dev > /dev/null
work=$(mktemp -d)
cd "$work"
apt-get source -qq wayfire > /dev/null
cd wayfire-*/plugins/blur
tr -d '\r' < "$here/glass.patch" | patch -p1
# shellcheck disable=SC2046  # the compiler flags are a list
g++ -shared -fPIC -O2 -std=c++17 -DWLR_USE_UNSTABLE -DWAYFIRE_PLUGIN $(pkg-config --cflags wayfire) \
    blur.cpp blur-base.cpp box.cpp gaussian.cpp kawase.cpp bokeh.cpp -o "$out"
rm -rf "$work"