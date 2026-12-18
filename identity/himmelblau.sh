#!/bin/sh
# Builds Himmelblau, which lets a Microsoft Entra ID account open the session
# of an install made with --identity (milvagoos-install). Usage: himmelblau.sh OUTDIR
# OUTDIR also gets himmelblau-source.tar.xz, its corresponding source (GPL-3.0),
# published next to the medium: the release, every Rust crate it is built
# from (vendored before the build, so the packages come from exactly that
# tree) and this recipe.
# Three packages come out: the daemon (with TPM support), its PAM module and
# its name-service module. Nothing for the browser: no sign-in is passed on to
# Chrome.
# Runs in the build container, never in the image: the compiler stays out of
# MilvagoOS.
#
# Himmelblau (GPL-3.0) is not in Debian, and its own stable package repository
# is a paid one: built here from the project's public sources, with the steps
# of its own Debian 13 recipe (Dockerfile.debian13 of that release).
# What is pinned, since nothing below is signed by its publisher:
#   the sources      one git commit, the release 4.0.11 (its tag is not signed)
#   the Rust crates  the checksums of the project's Cargo.lock (--locked)
#   the compiler     rustup's installer by its SHA-256, then a named Rust
#                    version, which rustup checks against the checksums of that
#                    release's manifest
#   cargo-deb        a named version, built with its own Cargo.lock
# A new Himmelblau release is a new commit here, read before it is trusted.
# ponytail: the installed system has no repository to update these packages
# from: a fix for Himmelblau reaches a machine with a new MilvagoOS image.
set -eu
out=$1
here=$(dirname "$(readlink -f "$0")")
commit=aee89a7c627082bdf3a29ecdf3258fef46d6d430   # 4.0.11, 2026-12-08
rustup=1.29.3
rustup_sha256=b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55
rust=1.100.1
cargo_deb=3.8.0

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# The project's list, less what only its other packages need.
apt-get install -y -qq --no-install-recommends autoconf build-essential ca-certificates cmake curl gettext git \
    libcap-dev libclang-dev libdbus-1-dev libkrb5-dev libpam0g-dev libpcre2-dev libsqlite3-dev libssl-dev \
    libtool libtss2-dev libudev-dev libunistring-dev make pkg-config python3 systemd > /dev/null

work=$(mktemp -d)
export RUSTUP_HOME="$work/rustup" CARGO_HOME="$work/cargo" HIMMELBLAU_ALLOW_MISSING_SELINUX=1
curl -fsSL -o "$work/rustup-init" "https://static.rust-lang.org/rustup/archive/$rustup/x86_64-unknown-linux-gnu/rustup-init"
echo "$rustup_sha256  $work/rustup-init" | sha256sum -c - > /dev/null
chmod +x "$work/rustup-init"
"$work/rustup-init" -y -q --profile minimal --default-toolchain "$rust" --no-modify-path
PATH="$CARGO_HOME/bin:$PATH"
cargo install -q --locked --version "$cargo_deb" cargo-deb

git clone -q https://github.com/himmelblau-idm/himmelblau "$work/src"
cd "$work/src"
git checkout -q "$commit"
[ "$(git rev-parse HEAD)" = "$commit" ]
mkdir -p .cargo "$out"
# The configuration printed (to standard output, which -q silences) points the
# build at vendor/; appended, as the project may have one of its own.
cargo vendor --locked --versioned-dirs vendor 2> /dev/null >> .cargo/config.toml
grep -q 'directory = "vendor"' .cargo/config.toml
cp "$here/himmelblau.sh" milvagoos-build.sh
XZ_OPT=-T0 tar -cJf "$out/himmelblau-source.tar.xz" --exclude=./.git --transform 's,^\.,himmelblau-4.0.11,' .
python3 src/common/scripts/gen_param_code.py --gen-man --man-output man/man5/himmelblau.conf.5
make deb-servicefiles
cargo deb --locked --features tpm --deb-revision=debian13 -p himmelblaud
cargo deb --locked --multiarch=same --deb-revision=debian13 -p nss_himmelblau
cargo deb --locked --multiarch=same --deb-revision=debian13 -p pam_himmelblau
cp target/debian/himmelblau_*.deb target/debian/nss-himmelblau_*.deb target/debian/pam-himmelblau_*.deb "$out/"
[ "$(find "$out" -name '*.deb' | wc -l)" -eq 3 ]
cd /
rm -rf "$work"
