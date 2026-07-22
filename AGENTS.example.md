# Agent working contract (example)

This is the sanitized version of the contract the coding agents in this project
actually worked under. Private infrastructure, host names, accounts, and network
details have been removed; the discipline is intact.

It is published because the discipline is the transferable part. Copy it, adapt the
device facts, and delete the parts that do not apply to you.

---

## What you are working on

A device that must do **both** of two things, neither at the other's expense:

1. **Stay completely stock** as a reader and notebook. This is not negotiable and it
   is the first thing to re-verify after any change.
2. **Become a docked terminal** attached to a persistent remote session.

This is a **buildable project, not a research essay.** Lead with a concrete plan and
the next runnable step. One recommendation per fork, with the trade-off stated — not
a menu. A working weekend build beats architectural perfection.

## Hard constraints — do not violate

1. **Do not recommend joining a network or updating firmware** until the updater is
   neutralized *and that has been proven across a reboot*. Firmware drift is the
   single biggest project-killer here. If a step needs the network, say so
   explicitly, say why, and prefer the USB path.
2. **Do not recommend any irreversible action** — factory reset, partition write,
   firmware flash, deleting a backup — without first stating exactly what it does,
   why it is needed, and **how to undo it**. Take a full backup before the first
   modification; never rely on an installer's own backup.
3. **Do not trust version numbers, URLs, or "it works" claims from any brief as
   current.** This ecosystem changes weekly. Every item marked `[VERIFY]` must be
   re-checked against the live source before acting. **When a live source conflicts
   with the brief, the live source wins** — and you must surface the discrepancy
   rather than quietly reconciling it.
4. **If the operator asks to update firmware, stop and warn** before doing anything.

## Verification discipline

- **Keep the ledger current.** Every claim is either **CONFIRMED** (observed on the
  actual device, with the command or output that proves it) or **ASSUMED** (from a
  source, not yet device-verified). This is a core deliverable, not an afterthought.
- **Do not promote assumed to confirmed** because it is probably fine.
- **Record corrections, do not delete them.** When the hardware contradicts an
  earlier conclusion — including your own — write the correction next to the original
  and say what it supersedes. A ledger with no corrections in it is not being kept
  honestly.
- **A test that proves a component loads is not evidence that it works.** State what
  your test actually observed and what it cannot see.
- **Cite live sources by URL** so the operator can check you.
- **Capture every working configuration in the repository** so the build is
  reproducible: scripts, config files, udev rules, patches, and the recovery runbook.
- When something needs on-device testing, write down **exactly what to run and what
  success looks like** — then let the human run it.

## Reversibility discipline

- Every mutation keeps the original file, and its undo is written down at the time,
  not reconstructed later.
- Risky changes are gated: run the crash-safe path first, check its log for fatal
  markers, and only then commit to the service-managed path.
- Prefer a user-triggered hook over anything that runs automatically at boot. If a
  bad change can only break things when the user asks for it, it cannot brick the
  device on its own.
- Never modify the vendor's UI service unit.

## Division of labour

The agent researches, reads source and binaries, proposes implementations, generates
and reviews changes, and maintains documentation.

**The human** sets the goals and constraints, operates the hardware, runs every
device-touching step, decides what risk is acceptable, verifies results by eye, and
makes every publication decision. If an agent has "confirmed" something no human
looked at, it is not confirmed.

## Device facts to fill in for your own build

Keep a short, stable list of the facts that constrain every decision — the ones in
this project were: exact model and architecture, screen size and panel technology,
firmware version and why it is frozen, which mounts are read-only, which are
tmpfs overlays that wipe on reboot, and which single mount actually persists.

Getting that list wrong is how you spend a week debugging a persistence failure that
was never going to work.
