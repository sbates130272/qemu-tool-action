#!/usr/bin/env python3
"""Write a fleet XML overlay that takes a shipped fleet's images from ghcr.io.

    ghcr-overlay.py FLAVOR OUTPUT [QEMU_TOOL]

The fleets qemu-tool ships name their images on Docker Hub, which now and
then refuses anonymous pulls from hosted runners (401 and 429 from its
token service). The same images are copied to ghcr.io by digest. This reads
the fleet of FLAVOR as the installed qemu-tool ships it and writes, for
every element whose value is an image under docker.io/sbates130272/, the
same element with the same repository and tag on ghcr.io.

Read from the installed fleet and not written down here, so that a new
qemu-tool release with newer images is followed without a change to this
repository. If the copy on ghcr.io does not have them yet, the pull fails
and says which.

<publish-ref> is left alone: it is where publish-qcow pushes, and nothing a
fleet pulls.
"""

import shutil
import sys
from pathlib import Path
from xml.etree import ElementTree

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import qemu_tool_action as qta  # noqa: E402

FROM = "docker.io/sbates130272/"
TO = "ghcr.io/sbates130272/"
NOT_PULLED = {"publish-ref"}


def moved(fleet: Path) -> dict[str, str]:
    """element -> ghcr.io ref, for the top-level image refs of a fleet."""
    found = {}
    for child in ElementTree.parse(fleet).getroot():
        name = child.tag.rsplit("}", 1)[-1]
        value = (child.text or "").strip()
        if value.startswith(FROM) and name not in NOT_PULLED:
            found[name] = TO + value[len(FROM):]
    return found


def main() -> None:
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    flavor, output = sys.argv[1], Path(sys.argv[2])
    tool = sys.argv[3] if len(sys.argv) == 4 else shutil.which("qemu-tool")
    if not tool:
        sys.exit("no qemu-tool on PATH; run the action's install first")
    fleets = qta.shipped_fleets(qta.tool_python(tool))
    if flavor not in fleets:
        sys.exit(f"this qemu-tool ships no flavor {flavor!r}: {sorted(fleets)}")
    elements = moved(Path(fleets[flavor]))
    if not elements:
        # A qemu-tool whose fleets already name another registry needs no
        # overlay; an empty one is still a fleet XML the action can layer.
        print(f"{fleets[flavor]} names nothing under {FROM}")
    output.write_text(qta.render_overlay(elements))
    for name, value in elements.items():
        print(f"  <{name}> {value}")
    print(f"wrote {output}")


if __name__ == "__main__":
    main()
