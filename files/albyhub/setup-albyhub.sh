#!/bin/sh
# setup-albyhub.sh: install the Alby Hub server binary into home
# (INSTALL.md section 13). There is no in-repo source: this fetches
# the official getAlby/hub server release tarball, pinned below by
# version and SHA-256 (the hash is taken from the release's signed
# manifest), verifies it, and installs bin/albyhub and
# lib/libldk_node.so under /home/hatch/albyhub, preserving the
# $ORIGIN/../lib layout the binary uses to find its library.
#
# To move to another release, change ALBYHUB_VERSION and
# ALBYHUB_SHA256 together, verifying the new hash against the
# release's signed manifest first. An already-installed binary is
# left alone; remove /home/hatch/albyhub to reinstall or upgrade.
#
# This script starts NOTHING: it never runs the hub. Starting is
# bootstrap-albyhub.sh's job, gated by the autostart flag that
# INSTALL.md section 13 creates only when first-run setup is ready.
set -e

HOME=/home/hatch
export HOME

ALBYHUB_VERSION=1.24.11
ALBYHUB_TARBALL_URL=https://github.com/getAlby/hub/releases/download/v$ALBYHUB_VERSION/albyhub-Server-Linux-x86_64.tar.bz2
ALBYHUB_SHA256=9d7102072509f43b3def49be72720166b8b4c8788e0adbd9fd0ef96373e6e92f

DEST=/home/hatch/albyhub
DEST_BIN="$DEST/bin/albyhub"

if [ -x "$DEST_BIN" ]; then
  echo "setup-albyhub.sh: $DEST_BIN already installed; leaving it alone (remove $DEST to reinstall)"
  exit 0
fi

tmp=$(mktemp -d)
if ! curl -fsSL --max-time 120 -o "$tmp/albyhub.tar.bz2" "$ALBYHUB_TARBALL_URL"; then
  echo "setup-albyhub.sh: could not download Alby Hub $ALBYHUB_VERSION; nothing was installed" >&2
  rm -rf "$tmp"
  exit 1
fi
if ! echo "$ALBYHUB_SHA256  $tmp/albyhub.tar.bz2" | sha256sum -c - >/dev/null; then
  echo "setup-albyhub.sh: the Alby Hub $ALBYHUB_VERSION tarball failed its checksum; nothing was installed" >&2
  rm -rf "$tmp"
  exit 1
fi

# The release tarball records ownership as uid/gid 1001; extract
# with --no-same-owner so an unprivileged unpack works.
mkdir -p "$tmp/x"
tar --no-same-owner -xjf "$tmp/albyhub.tar.bz2" -C "$tmp/x"
BIN=$(find "$tmp/x" -type f -name albyhub | head -n 1)
LIB=$(find "$tmp/x" -type f -name libldk_node.so | head -n 1)
if [ -z "$BIN" ] || [ -z "$LIB" ]; then
  echo "setup-albyhub.sh: albyhub binary or libldk_node.so not found in tarball; nothing was installed" >&2
  rm -rf "$tmp"
  exit 1
fi

mkdir -p "$DEST/bin" "$DEST/lib"
cp "$BIN" "$DEST_BIN"
cp "$LIB" "$DEST/lib/libldk_node.so"
chmod 755 "$DEST_BIN"
rm -rf "$tmp"

echo "setup-albyhub.sh: Alby Hub $ALBYHUB_VERSION installed at $DEST_BIN. Nothing was started."
