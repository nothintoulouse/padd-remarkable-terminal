# Does Claude-Code-on-an-e-reader still need tmux?

**Date:** 2026-07-07 · **Author:** Claude (synthesis of three research agents + primary-source & on-device verification)
**Companion to:** `2026-07-07-eink-tui-scrolling-landscape.md` (the rendering/scrolling report)
**Audience note:** written to be read straight through by someone technical but not a terminal-internals specialist.

---

## 0. The one-sentence answer

**Your instinct is right — but for a subtler reason than "tmux is old."** tmux isn't a bad multiplexer; it's the **wrong layer**, because the one job it does in your stack — *keep a session alive across disconnects* — has moved **inside Claude Code itself** (native background sessions + `claude attach`), which is app-aware and, as a bonus, forces the e-ink-friendly renderer. Verified available on your the remote host install (v2.1.203).

**Recommendation:** replace `tmux new -A -s move` with a **persistent Claude Code background session** you re-attach to. Keep **abduco** (a 200-line detach tool) in your pocket as the conservative fallback — *not* tmux.

---

## 1. First, untangle three layers (this is where the confusion lives)

You said "I run cmux, and tmux feels archaic." Those are **two different layers**, and the research made that concrete:

- **cmux** = a native **macOS GUI app** (Swift/AppKit on libghostty). It's the *Mac end* of your workflow — the fancy window where you launch Claude. On the reMarkable, the equivalent slot is **rm-literm**. cmux **cannot** run on the device and **is not** a multiplexer — it has no detach/reattach-across-a-drop. So cmux is a *peer to rm-literm*, not a replacement for tmux. Dropping tmux doesn't touch cmux.
- **tmux** = the thing on **the remote host** that keeps your Claude session alive when the e-reader's SSH connection dies, so you can reconnect and it's still there. *This* is the layer in question.
- **rm-literm** = the dumb VT emulator on the device that just draws whatever bytes arrive.

So the real question is narrow: **what keeps a long Claude task alive on the remote host across a disconnect, and lets the e-reader re-attach to it?** That's tmux's only real job here — it does nothing for Claude's scrollback (Claude is an alternate-screen app; see the companion report).

---

## 2. The four tools you named — verdict

All four are real projects (none hallucinated), verified against primary GitHub repos. But most don't fit:

| Tool | What it actually is | Fit for PADD device leg |
|---|---|---|
| **cmux** (`manaflow-ai/cmux`) | macOS GUI terminal app (libghostty) for running agents in parallel | ❌ It's your *Mac* terminal, not a multiplexer; can't run on the device |
| **latch** (`unixshells/latch`) | Go multiplexer that **bundles native mosh + SSH + WebSocket** transport into one binary ("tmux you can mosh into") | ⚠️ Genuinely interesting — collapses mosh+tmux into one thing — but young (~38★). **Spike-only**, not a dependency |
| **herdr** (`ogulcancelik/herdr`) | Rust multiplexer with a live **agent-state sidebar** | ❌ The sidebar = constant repaints; wrong for Gallery 3. A desktop tool |
| **NTM** (`Dicklesworthstone/ntm`) | Orchestration layer **on top of tmux** for multi-agent swarms | ❌ *Is* tmux underneath, plus dashboard chrome = strictly more redraw |

**Takeaway:** herdr/NTM solve multi-agent-swarm problems you don't have and add redraw churn. latch is the only one worth a curiosity spike (native mosh consolidation), later. None is the answer.

---

## 3. The broader multiplexer landscape — and the surprise

Ranked strictly for *this* job (keep a remote Claude TUI alive, view calmly on e-ink):

- **tmux is not actually archaic *as a multiplexer*.** It's the only tool that is *both* a persistence layer *and* a correct **synchronized-output relay**: a change merged Dec 2025 (PR #4744) makes tmux **buffer Claude's DEC-2026 "atomic frame" markers and forward whole frames** to rm-literm, instead of half-painted ones. Configured minimally (`status off`, `:sync` feature on) it actively *helps* e-ink. So if we kept a multiplexer, tmux would still be the right one.
- **abduco / dtach** — bare detach, *no* windows, *no* chrome, byte-transparent. If you only ever run one full-screen Claude pane, this is **strictly calmer** than tmux (it adds zero redraws of its own; Claude's frames pass through untouched). The "do one thing perfectly" pick. `abduco` is the maintained one; both run on the remote host, no device build.
- **Everything shiny is irrelevant here.** WezTerm-mux, Kitty, Ghostty, Warp all require *their own GUI client* to be the viewing terminal — none can render to a dumb Qt VT like rm-literm, and Kitty/Ghostty/Warp explicitly tell you to use tmux for session survival. Zellij has session resurrection but a *tracked SSH sync-corruption bug* (#4693) that a slow e-ink-over-tailnet link would provoke.
- **mosh** would be the ideal reconnect layer, but it's **blocked** — the device has no kernel TUN, so Tailscale runs userspace-only and can't carry mosh's UDP (confirmed, LOG 2026-06-23). It stays blocked until a public-IP UDP route exists.

So the multiplexer contest is really "**tmux vs. abduco vs. drop it entirely**." Which brings us to the actual finding.

---

## 4. The pivot: Claude Code now persists sessions *itself* (verified)

Here's what changes the whole calculus. There are **two different Claude Code persistence mechanisms**, and conflating them is the trap:

**(a) `--continue` / `--resume` = transcript *replay*, not live reattach.** These reopen a *saved conversation* into a **new** process. If your SSH drops mid-task, `--continue` gives you the conversation back but **any in-flight tool call is lost** — it's a reconstruction. This is *not* a tmux replacement.

**(b) Background sessions + attach = a native, live, server-side supervisor.** *This* is the tmux replacement. Confirmed in the docs and on your install:
- A **separate supervisor process** hosts sessions that "keep running without a terminal attached." Start one with **`claude --bg "<prompt>"`** or **`/bg`** inside a session (both confirmed present on your v2.1.203).
- "You can close your shell, or start a new interactive session, and your dispatched work keeps going." **Survives the SSH drop.**
- "Session state persists on disk through auto-updates and supervisor restarts… preserved when your machine sleeps. Their processes resume on wake and the supervisor reconnects."
- **Re-attach the *live* session** from any terminal (`claude attach <id>`, or step in from the `claude agents` view). As of v2.1.200 it even "continues the interrupted response from where it left off."
- Companion verbs: `claude agents` (a whole dashboard), `claude logs <id>`, `claude stop <id>`, `claude respawn <id>`, `claude agents --json` (machine-readable — so `sf-menu` can resolve the session id).

What survives an SSH drop, **with no multiplexer at all:**

| How you run Claude | Process survives drop? | Re-attach the *live* session? |
|---|---|---|
| Foreground `claude` | **No** — tied to the terminal, dies on close | No (only `--continue` transcript replay) |
| **`claude --bg` / `/bg`** | **Yes** — supervisor keeps it | **Yes** — the tmux-equivalent |
| `claude -p` headless | No | No |

**And the e-ink bonus:** attached/background sessions are **forced into fullscreen rendering** — the alternate-screen mode with *atomic redraws*, "only render what's visible," flat memory, pinned input box, and native discrete paging (`PgUp`/`PgDn`, `Ctrl+O` transcript pager, `/focus`). That's precisely the coalescing you were hand-tuning tmux toward — you get it for free. (One caveat to eyeball: fullscreen repaints a *viewport region* rather than appending lines; a bad interaction with Gallery 3 partial-refresh is possible but unlikely. Worth one on-device look.)

---

## 5. Transport stops being load-bearing

Once persistence lives *server-side inside Claude Code*, **the connection becomes disposable.** A long agent task no longer depends on the pipe staying up — it runs under the supervisor on the remote host regardless. A dropped SSH is now a cosmetic annoyance you fix with a reattach, not lost work. Consequences:

- **mosh is no longer needed for durability** (its main selling point here). Good, because it's blocked anyway.
- Plain SSH + **autossh** (or `ServerAliveInterval`/`ServerAliveCountMax`) to auto-reconnect the byte pipe is *sufficient* — a 2-line config change, no new binaries, no TUN.

---

## 6. Architectures, scored (●●● strong · ● weak)

| # | Architecture | Durability | E-ink calmness | Long-output paging | Simplicity | We build/maintain |
|---|---|---|---|---|---|---|
| **A** | literm → SSH → **tmux** → Claude (status quo) | ●●● but keeps a *dead* pane if claude crashes | ●● extra TERM boundary; the `1;2c` DA-leak, status-line/color churn | ●● tmux copy-mode (blind to alt-screen) | ●● 9 config layers | ●● ongoing quirks |
| **B** ⭐ | literm → SSH → **Claude native `--bg` + attach** (no mux) | ●●● app-aware; live reattach, survives sleep, resumes interrupted reply | ●●● one fewer layer; atomic fullscreen redraws | ●●● native `PgUp`/`Ctrl+O`/`/focus` | ●●● point `sf-menu` at attach | ●●● ride CC's feature (research preview) |
| **C** | literm → **mosh** → Claude | ●● if it could run | ●●● frame coalescing | ●● weak scrollback | ● **blocked (no TUN)** | ●● |
| **D** | literm → SSH → **abduco** → Claude | ●●● minimal pty persistence | ●●● transparent passthrough | ● none of its own | ●●● `brew install`, server-side | ●●● tiny, stable |
| **E** | thin custom device client over `--output-format stream-json` | ●● you build it | ●●● total control | ●●● you build it | ● huge surface | ● **high** — reimplement the whole TUI |

---

## 7. Recommendation

1. **B — drop tmux, use Claude Code background sessions.** The durability tmux provided moves *into* Claude Code and becomes app-aware; you also get the e-ink-friendly fullscreen renderer for free. Best on four of five axes.
2. **D — abduco** as the conservative fallback if the research-preview churn bites. Strips tmux's rendering interference, keeps bulletproof pty persistence, zero device work.
3. **A — status quo tmux** only earns its keep if you run *more than Claude Code* on the device — which you don't.
4. **C — mosh:** revisit only if you ever build the public-IP UDP route; buys comfort, not correctness.
5. **E — custom client:** the right idea for a "perfect paged e-ink" someday; wrong effort/reward now.

### The single highest-leverage change
**Swap the remote command from `tmux new -A -s move` → attach a persistent Claude Code background session.** Dispatch it once (`claude --bg`, named `move`); have `sf-menu.sh`/`launch.sh` resolve its id via `claude agents --json` and attach it. This one change **removes the tmux layer** (and with it the two-TERM boundary, the `1;2c` Device-Attributes leak, and the status-line/color churn our own `STACK-ARCHITECTURE.md` flags as e-ink irritants), **moves durability server-side** (SSH may now drop freely), and **gives native discrete paging** — the calmest fit for Gallery 3.

### Sequencing / prerequisites (do in this order)
1. **✅ Already done:** the literm colour patch (`dist/literm-aarch64-eink.so`, deployed today) fixes bold→grey *at the emulator*. That's what makes dropping tmux viable — today `move` only renders readable mono because it force-feeds truecolour `#000000` via a tmux `window-style` hack. With the terminal fixed, that hack is obsolete.
2. **✅ Verified:** the remote host Claude Code is **v2.1.203** — past the v2.1.139 (background) and v2.1.200 (resume-interrupted) thresholds. No blocker.
3. **Add autossh / `ServerAliveInterval`** to the Dropbear SSH invocation so the now-disposable pipe auto-reconnects.
4. **One on-device look** at fullscreen redraw on Gallery 3 before fully committing — the only INFERRED risk here.
5. Keep `sf-menu`'s old tmux path as a one-key fallback during the transition.

### Two limits to know (both fine for you)
- Background sessions are **local to the remote host and stop on host *shutdown*** (they survive *sleep*). Non-issue for an always-on Mac Mini — and plain tmux would also die on shutdown.
- It's a **research-preview** feature; keybindings/flags may shift. That's the entire reason **D (abduco)** exists as the fallback, rather than reverting to tmux.

---

## 8. Trust notes

- **CONFIRMED (primary docs + on-device):** all four named tools exist and are correctly characterised; tmux's DEC-2026 relay (PR #4744); the multiplexer/GUI-terminal fit verdicts; Claude Code background sessions + supervisor + `--bg`/`agents` (present on your v2.1.203); forced-fullscreen on attach; `--continue`/`--resume` are replay-not-live; the no-TUN → no-mosh constraint (repo LOG).
- **VERIFY-AT-IMPLEMENTATION:** the exact reattach invocation (`claude attach <id>` vs. attaching from `claude agents`) — the *capability* is confirmed; confirm the precise command on-device when we wire `sf-menu`.
- **INFERRED (the one real risk):** that fullscreen viewport-repaint plays nicely with Gallery 3 partial-refresh. Needs one eyeball. `latch`'s maturity (~38★) is a separate, spike-gated risk.

## 9. Sources
Claude Code — agent view / background sessions: https://code.claude.com/docs/en/agent-view · sessions & JSONL: https://code.claude.com/docs/en/sessions · fullscreen (forced on attach): https://code.claude.com/docs/en/fullscreen · headless/stream-json: https://code.claude.com/docs/en/headless
tmux DEC-2026 relay (PR #4744): https://github.com/tmux/tmux/pull/4744 · sync spec: https://gist.github.com/christianparpart/d8a62cc1ab659194337d73e399004036
abduco: https://github.com/martanne/abduco · Zellij SSH sync bug: https://github.com/zellij-org/zellij/issues/4693 · Kitty no-persistence: https://github.com/kovidgoyal/kitty/issues/9318 · Warp: https://github.com/warpdotdev/Warp/issues/2106 · Blink mosh: https://docs.blink.sh/advanced/advanced-mosh
Named tools: latch https://github.com/unixshells/latch · herdr https://github.com/ogulcancelik/herdr · NTM https://github.com/Dicklesworthstone/ntm · cmux https://github.com/manaflow-ai/cmux
mosh: https://mosh.org/ · Repo cross-refs: `docs/LAB-NOTEBOOK.md` (no-TUN, literm patch), `docs/ARCHITECTURE.md` (the layer count + `1;2c` leak).
