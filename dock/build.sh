#!/bin/sh
# Builds MilvagoOS's dock (milvagoos-dock.c). Usage: build.sh OUT
# Runs in the build container, never in the image: the compiler and the
# development files stay out of MilvagoOS. GTK 3 and gtk-layer-shell, which it
# uses, are in the image already (the menu bar's).
# The window list protocol (wlr foreign-toplevel management) is not packaged
# by Debian: its description comes from the wlroots project, pinned by commit
# and checked by SHA-256, and wayland-scanner turns it into C.
set -eu
out=$1
here=$(dirname "$(readlink -f "$0")")
apt-get update -qq
apt-get install -y -qq --no-install-recommends gcc dpkg-dev pkg-config curl ca-certificates \
    libgtk-3-dev libgtk-layer-shell-dev libwayland-dev libwayland-bin > /dev/null
gen=$(mktemp -d)
proto=https://gitlab.freedesktop.org/wlroots/wlr-protocols/-/raw/1106a4a1c57562ddd438c547da4c0d6dc150d624/unstable/wlr-foreign-toplevel-management-unstable-v1.xml
curl -fsSLo "$gen/toplevel.xml" "$proto"
echo "a5a030786a9281e90542eb7c4084f0dbd6a50a7a2975cafa01fa848eebe6de15  $gen/toplevel.xml" | sha256sum -c - > /dev/null
wayland-scanner client-header "$gen/toplevel.xml" "$gen/wlr-foreign-toplevel-management-unstable-v1-client-protocol.h"
wayland-scanner private-code "$gen/toplevel.xml" "$gen/toplevel-protocol.c"
# shellcheck disable=SC2046  # the compiler flags are lists
DEB_BUILD_MAINT_OPTIONS=hardening=+all cc -std=c11 -Wall -Wextra -I"$gen" \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get CPPFLAGS) \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get CFLAGS) \
    $(pkg-config --cflags gtk+-3.0 gtk-layer-shell-0 gio-unix-2.0 wayland-client) \
    "$here/milvagoos-dock.c" "$gen/toplevel-protocol.c" \
    $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get LDFLAGS) \
    $(pkg-config --libs gtk+-3.0 gtk-layer-shell-0 gio-unix-2.0 wayland-client) -o "$out"
rm -rf "$gen"
