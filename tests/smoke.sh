#!/usr/bin/env bash
# Drive the action's entry point the way a runner does, without a runner:
# install qemu-tool into a scratch directory and run commands through it,
# then check the two things the action assumes about qemu-tool that only a
# real install can show. Boots nothing.
#
#   tests/smoke.sh                 qemu-tool from PyPI, the action's default
#   QEMU_TOOL_VERSION=2.1.0 tests/smoke.sh      that release from PyPI
#   tests/smoke.sh SOURCE_DIR      from the qemu/ directory of a checkout
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
for f in out env path state summary; do : > "$scratch/$f"; done
source_dir=${1:-}
# A version is only given when no source is: the action takes one or the other.
asked=
[ -n "$source_dir" ] || asked=${QEMU_TOOL_VERSION:-}

act() {
  env GITHUB_OUTPUT="$scratch/out" GITHUB_ENV="$scratch/env" \
      GITHUB_PATH="$scratch/path" GITHUB_STATE="$scratch/state" \
      GITHUB_STEP_SUMMARY="$scratch/summary" RUNNER_TEMP="$scratch" \
      GITHUB_RUN_ID=1 GITHUB_JOB=smoke \
      "INPUT_WORK-DIR=$scratch/work" "INPUT_SETUP-HOST=false" \
      "INPUT_QEMU-TOOL-SOURCE=$source_dir" \
      "INPUT_QEMU-TOOL-VERSION=$asked" "INPUT_OPERATION=$1" \
      "INPUT_ARGS=$2" \
      python3 "$here/qemu_tool_action.py" main
}
fail() { echo "FAIL: $*"; exit 1; }

act command "--version"
act command "run-vm --vm-name smoke --dry-run --no-kvm" > "$scratch/dry"
tail -n 3 "$scratch/dry"
act command "--version" > "$scratch/again"
grep -q "reusing the install" "$scratch/again" || fail "the second step reinstalled"
grep -q "^qemu-tool-version<<" "$scratch/out" || fail "no qemu-tool-version output"

tool="$scratch/work/action/.tool/bin/qemu-tool"
py="$scratch/work/action/.tool/venv/bin/python"
version=$("$tool" --version)
# An exact version asked for is the one installed: without this, a run meant
# for 2.1.0 that got the default would pass as if it had covered 2.1.0.
case "$asked" in
  [0-9]*) [ "$version" = "qemu-tool $asked" ] || fail "asked for $asked, got '$version'" ;;
esac

# What the stack's containers run is one of two things, and which is asked
# of the package, as the action asks it.
ask() {
  python3 - "$here" "$@" <<'EOF'
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import qemu_tool_action as qta
if sys.argv[2] == "mounts":
    print("yes" if qta.mounts_package(sys.argv[3]) else "no")
elif sys.argv[2] == "env":
    print(" ".join(f"{k}={v}" for k, v in
                   qta.stack_tool_env(Path(sys.argv[3])).items()))
elif sys.argv[2] == "fleet":
    print(qta.shipped_fleets(sys.argv[3])[sys.argv[4]])
else:
    print("placed", qta.container_source(sys.argv[3], Path(sys.argv[4]))[0])
EOF
}
mounts=$(ask mounts "$py")
case "$version" in
  "qemu-tool 2."*|"qemu-tool 3."*) [ "$mounts" = no ] || fail "$version mounts its package" ;;
  "qemu-tool 4."*) [ "$mounts" = yes ] || fail "$version does not mount its package" ;;
esac

# Every flavor this qemu-tool ships: its fleet takes the action's overlay,
# renders, and yields an inventory the action can read. The repository's
# examples too, on the qemu-tool they are written for: 4 and later.
examples=()
[ "$mounts" = no ] || examples=("$here/examples/fleet-minimal.xml" "$here/examples/fleet-baked.xml")
python3 "$here/tests/render_flavors.py" "$tool" "$py" "$scratch/render" \
  ${examples[@]+"${examples[@]}"}

if [ "$mounts" = yes ]; then
  # qemu-tool 4 and later: quick-start copies its package into the stack
  # directory, compose is told where by QEMU_TOOL_PKG, and each container
  # runs it from the mount with the image's python3 and nothing installed.
  # The same here: the copy, the variable the action gives `command`, and
  # the entrypoint's line, under the runner's python3 and not the venv's.
  grep -q 'QEMU_TOOL_PKG' "$scratch/render/default/docker-compose.yml" \
    || fail "the rendered stack does not read QEMU_TOOL_PKG"
  package=$("$py" -c 'import qemu_tool, pathlib; print(pathlib.Path(qemu_tool.__file__).resolve().parent)')
  mkdir -p "$scratch/stack/qemu-tool"
  cp -r "$package" "$scratch/stack/qemu-tool/qemu_tool"
  named=$(ask env "$scratch/stack")
  [ "$named" = "QEMU_TOOL_PKG=$scratch/stack/qemu-tool/qemu_tool" ] \
    || fail "command would be given '$named'"
  (cd / && PYTHONPATH="$scratch/stack/qemu-tool" PYTHONDONTWRITEBYTECODE=1 \
     python3 -m qemu_tool run-vm --vm-name smoke --dry-run --no-kvm) > /dev/null \
    || fail "the mounted package cannot run-vm"
  echo "containers would mount: $version"

  # The overlay CI layers on a shipped fleet to pull its images from
  # ghcr.io: qemu-tool reads the two together, and nothing of ours in the
  # rendered stack is left on Docker Hub.
  for flavor in default storage; do
    "$here/tests/ghcr-overlay.py" "$flavor" "$scratch/ghcr-$flavor.xml" "$tool" > /dev/null
    "$tool" gen-compose --xml "$(ask fleet "$py" "$flavor")" \
      --xml "$scratch/ghcr-$flavor.xml" --output-dir "$scratch/ghcr-$flavor" > /dev/null \
      || fail "qemu-tool does not read the $flavor fleet with the ghcr.io overlay"
    if grep -q 'docker\.io/sbates130272/' "$scratch/ghcr-$flavor/docker-compose.yml"; then
      fail "the $flavor stack still names an image of ours on Docker Hub"
    fi
    grep -q 'ghcr\.io/sbates130272/' "$scratch/ghcr-$flavor/docker-compose.yml" \
      || fail "the $flavor stack names nothing on ghcr.io"
  done
  echo "shipped fleets, with the ghcr.io overlay: no image of ours on Docker Hub"
else
  # Before qemu-tool 4, deprecated: the containers build the tree the
  # action places for them. These are the lines gen-compose renders into
  # each qemu service, run here against that tree; the version they produce
  # has to be the runner's.
  ask place "$py" "$scratch/stack"
  [ -f "$scratch/stack/qemu/pyproject.toml" ] || fail "no source tree was placed"
  named=$(ask env "$scratch/stack")
  [ "$named" = "QEMU_TOOL_SRC=$scratch/stack" ] || fail "command would be given '$named'"
  cp -r "$scratch/stack/qemu" "$scratch/qemu-tool-build"
  rm -rf "$scratch/qemu-tool-build/build" "$scratch"/qemu-tool-build/*.egg-info
  python3 -m venv "$scratch/qemu-tool-venv"
  "$scratch/qemu-tool-venv/bin/pip" install -q setuptools wheel
  "$scratch/qemu-tool-venv/bin/pip" install -q --no-build-isolation -e "$scratch/qemu-tool-build"
  inside=$(cd / && "$scratch/qemu-tool-venv/bin/qemu-tool" --version)
  [ "$inside" = "$version" ] || fail "containers would run '$inside', the runner has '$version'"
  (cd / && "$scratch/qemu-tool-venv/bin/qemu-tool" run-vm --vm-name smoke --dry-run --no-kvm) > /dev/null \
    || fail "the placed tree cannot run-vm"
  echo "containers would run: $inside"
fi

echo "smoke OK"
