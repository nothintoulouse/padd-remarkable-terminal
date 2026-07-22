# Contributing

Contributions are welcome, especially reproduction reports from other devices and
firmware versions.

## The one rule that matters

**Do not represent untested behavior as confirmed.**

This project keeps a strict distinction, and pull requests must preserve it:

- **CONFIRMED** — you observed it on real hardware, and you say which device, which
  firmware version, what you ran, and what you saw.
- **ASSUMED** — it comes from documentation, upstream source, or someone else's
  report, and you have not verified it yourself.

If you correct something in `docs/LAB-NOTEBOOK.md`, **add the correction rather than
editing the original away**, and say what it supersedes. The corrections are some of
the most useful content in this repository.

## Reproduction reports

The most valuable contribution is a report of the form: device model, firmware
version, which step, what you expected, what happened. Negative results are wanted —
"this does not work on X" saves someone a weekend.

## Code

- Shell scripts should pass `shellcheck`, or carry a comment explaining the exception.
- Python should compile under `python3 -m py_compile` and avoid non-stdlib
  dependencies where practical (several scripts here are deliberately stdlib-only so
  they run on a constrained machine).
- **Never hardcode a host name, IP address, user name, MAC address, SSID, or absolute
  home directory path.** Use an environment variable with a clear failure message.
- Anything that mutates the device must keep the original and document its undo in the
  same change.

## Licensing of contributions

By contributing you agree your contribution is licensed under the licence governing
the file you changed — MIT for most of the repository, **GPL-2.0** for anything in
`patches/`. See `LICENSE`, `NOTICE.md`, and `PROVENANCE.md`.

If you add a file derived from an upstream project, you must add a row to
`PROVENANCE.md` naming the source, the exact upstream version, its licence, and your
modifications. A pull request that adds a derived file without a provenance row will
not be merged.

## What will not be accepted

- Compiled binaries of any kind.
- Anything copied from an upstream project without a known licence and exact
  attribution.
- Device state dumps, screenshots containing real scrollback, or anything carrying
  your own identifiers.
