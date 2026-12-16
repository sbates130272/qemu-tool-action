#!/usr/bin/env bash
# Is the qemu-tool in one of a running stack's containers the runner's?
#
#   tests/container-tool.sh CONTAINER mounted|built
#
# mounted, qemu-tool 4 and later: the runner's qemu_tool package, mounted at
# /opt/qemu-tool/qemu_tool, with nothing installed. A mounted package has no
# version to report, since it carries no dist metadata (`--version` says
# "unknown"), so its files are compared with the runner's.
#
# built, before qemu-tool 4 and deprecated: installed when the container
# started, from the tree the action placed, and reporting the runner's
# version.
set -euo pipefail

container=${1:?a container name} how=${2:?mounted or built}
fail() { echo "::error::$*"; exit 1; }
runner=$(qemu-tool --version)

case "$how" in
  mounted)
    entry=$(readlink -f "$(command -v qemu-tool)")
    py=$(head -n 1 "$entry" | sed 's/^#! *//; s/ .*//')
    package=$("$py" -c 'import os, qemu_tool; print(os.path.dirname(os.path.realpath(qemu_tool.__file__)))')
    # In one order on both sides: the container's shell and the runner's
    # sort a glob by different locales.
    # shellcheck disable=SC2016  # $1 is the inner shell's
    sums='cd "$1" && sha256sum ./*.py | LC_ALL=C sort -k 2'
    inside=$(docker exec "$container" sh -c "$sums" sh /opt/qemu-tool/qemu_tool) \
      || fail "$container has no qemu_tool package at /opt/qemu-tool"
    [ "$inside" = "$(sh -c "$sums" sh "$package")" ] \
      || fail "$container mounts a qemu_tool that is not the runner's ($runner)"
    if docker exec "$container" test -e /tmp/qemu-tool-venv; then
      fail "$container installed a qemu-tool of its own"
    fi
    echo "$container mounts the runner's package: $runner, $(echo "$inside" | wc -l) files"
    ;;
  built)
    inside=$(docker exec "$container" /tmp/qemu-tool-venv/bin/qemu-tool --version)
    echo "runner: $runner; container: $inside"
    [ "$inside" = "$runner" ] || fail "$container runs '$inside', the runner has '$runner'"
    docker exec "$container" test -d /qemu-tool-src/qemu/qemu_tool \
      || fail "$container was not built from the tree the action placed"
    ;;
  *) fail "mounted or built, not '$how'" ;;
esac
