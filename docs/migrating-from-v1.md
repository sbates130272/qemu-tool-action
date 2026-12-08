# Migrating from v1

v1 wrapped individual `qemu-tool` 1.x subcommands and loaded env-files.
`qemu-tool` 2.0 replaced env-files with fleet XML and renamed the stacks, so
v2 is a different action rather than an update:

| v1 | v2 |
| --- | --- |
| `operation: gen-vm` / `run-vm` / `gen-compose` / `compose` with per-flag inputs | `operation: command` with `args`, or `operation: install` and a `run:` step |
| `env-file` | `xml` (fleet XML), `xml-overlay` and `fleet` |
| `stack`, `compose-profiles`, `compose-args` | `flavor` / `xml`; `metrics: true` for the metrics profile |
| `wait-for-healthy` | `wait-for: ssh` (default) or `rdma` |
| `vm-manifest` output | Same name; entries gain host, user, key, RDMA and GPU fields, and `image_path` is gone |
| `vcpus`, `vmem`, `extra-args`, `wait-timeout` | Same names, new meaning: the size of every guest, flags for `quick-start up`, and the wait for the guests (default 900 s, was 120) |

A workflow that stays on `@v1` must set `qemu-tool-version` to a 1.x
release: v1 installs the latest `qemu-tool` by default, which is no longer
1.x, and v1's command lines no longer match it. That pins the runner only. The
containers of a 1.x stack install the latest release themselves, so a v1
fleet that starts containers is not kept working by the pin; move to `@v2`.
