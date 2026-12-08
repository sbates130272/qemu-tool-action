# Contributing

Bug reports and pull requests are welcome at
<https://github.com/sbates130272/qemu-tool-action>.

## Working on the action

```bash
python3 -m unittest discover -s tests   # no runner, no guest
tests/smoke.sh                          # installs qemu-tool into a scratch dir,
                                        # renders every fleet it ships
tests/smoke.sh ../qemu-minimal/qemu     # the same, against a checkout
tests/test_release.sh                   # the release workflow's tag logic
```

The action is `action.yml`, three dependency-free JavaScript shims, and
`qemu_tool_action.py`, which is standard-library Python.

CI also runs `actionlint`, `zizmor` and `shellcheck`, and boots guests through the
action on a hosted runner; `.github/workflows/ci.yml` says what each job
holds.

## Pull requests

- One change per pull request, with a test for it in `tests/test_action.py`
  where it can have one.
- An input or output that is added or changed is described in `action.yml`
  and in the README's tables, and has an entry under `[Unreleased]` in
  `CHANGELOG.md`.
- Commits are signed and carry a `Signed-off-by` line (`git commit -S -s`);
  `main` refuses unsigned commits.

How a release is cut is in [RELEASING.md](RELEASING.md).
