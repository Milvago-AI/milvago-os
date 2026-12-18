#!/bin/sh
# Builds the sign-in screen of an install made with --identity: where a person
# types a work address, then answers what the sign-in service asks (password,
# code, PIN). Usage: greeter.sh OUT SRC
# SRC: its corresponding source (GPL-3.0), published next to the medium: Debian's
# source package as downloaded, greeter.patch and this recipe.
# It is gtkgreet, the small greeter of greetd, taken from Debian's signed
# source package (GPL-3.0), with greeter.patch on top:
#   - no field to type another session command in: the session started is the
#     one the greeter was given, MilvagoOS's desktop;
#   - its widgets carry the names of MilvagoOS's lock screen, so one stylesheet
#     (theme/lock.css) dresses both, and a date under the clock;
#   - the service's messages are wrapped and no longer cut at 127 characters;
#   - the number to type in Authenticator, when the service gives one, shown big;
#   - its few words come from the session's translations (milvagoos-greeter).
# Built without the layer-shell mode, which showed nothing under Wayfire: the
# screen is an ordinary window, opened full screen and without a frame.
# Runs in the build container, never in the image.
set -eu
out=$1 src=$2
here=$(dirname "$(readlink -f "$0")")
sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources
apt-get update -qq
apt-get install -y -qq --no-install-recommends dpkg-dev patch gcc pkg-config libgtk-3-dev libjson-c-dev > /dev/null
work=$(mktemp -d)
cd "$work"
apt-get source -qq --download-only gtkgreet > /dev/null
cp "$here/greeter.patch" "$here/greeter.sh" .
XZ_OPT=-T0 tar -cJf "$src" --transform 's,^\./,gtkgreet-milvagoos/,' ./*
dpkg-source -x ./gtkgreet_*.dsc > /dev/null
cd gtkgreet-*/
tr -d '\r' < "$here/greeter.patch" | patch -p1
# This program reads passwords: Debian's full set of hardening flags.
export DEB_BUILD_MAINT_OPTIONS=hardening=+all
# shellcheck disable=SC2046  # the compiler flags are lists
cc -std=c11 $(dpkg-buildflags --get CPPFLAGS) $(dpkg-buildflags --get CFLAGS) \
    -DGETTEXT_PACKAGE='"gtkgreet"' -DLOCALEDIR='"/usr/share/locale"' \
    $(pkg-config --cflags gtk+-3.0 json-c) gtkgreet/*.c \
    $(dpkg-buildflags --get LDFLAGS) $(pkg-config --libs gtk+-3.0 json-c) -o "$out"
cd /
rm -rf "$work"
