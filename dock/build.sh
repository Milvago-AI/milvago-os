#!/bin/sh
# Builds MilvagoOS's dock (milvagoos-dock.c). Usage: build.sh OUT
# Runs in the build container, never in the image: the compiler and the
# development files stay out of MilvagoOS. GTK 3 and gtk-layer-shell, which it
# uses, are in the image already (the menu bar's).
set -eu
out=$1
here=$(dirname "$(readlink -f "$0")")
apt-get update -qq
apt-get install -y -qq --no-install-recommends gcc dpkg-dev pkg-config libgtk-3-dev libgtk-layer-shell-dev > /dev/null
# shellcheck disable=SC2046  # the compiler flags are lists
DEB_BUILD_MAINT_OPTIONS=hardening=+all cc -std=c11 -Wall -Wextra \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get CPPFLAGS) \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get CFLAGS) \
    $(pkg-config --cflags gtk+-3.0 gtk-layer-shell-0 gio-unix-2.0) "$here/milvagoos-dock.c" \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get LDFLAGS) \
    $(pkg-config --libs gtk+-3.0 gtk-layer-shell-0 gio-unix-2.0) -o "$out"
