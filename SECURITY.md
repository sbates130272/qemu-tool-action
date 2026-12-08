# Security policy

## Supported versions

| Version | Supported |
| --- | --- |
| `v2` (the newest 2.x release) | Yes |
| `v1` | No |

## Reporting a vulnerability

Report it privately, through
[Report a vulnerability](https://github.com/sbates130272/qemu-tool-action/security/advisories/new)
on the repository's Security tab, not in a public issue. Say which
release or commit, what an attacker needs, and what they get.

I will try to answer promptly. A fix is released as a patch on
`v2`, and the advisory is published once it is out.

## What is in scope

The action's own code: `action.yml`, the JavaScript shims and
`qemu_tool_action.py`. A problem in `qemu-tool` itself, in the guest image
or in the stack's container images belongs to
[qemu-minimal](https://github.com/sbates130272/qemu-minimal).

The guest image the shipped fleets boot is public, and so are the key and
password that log in to it. That is by design and is described under
"Security" in the README; it is not a vulnerability.
