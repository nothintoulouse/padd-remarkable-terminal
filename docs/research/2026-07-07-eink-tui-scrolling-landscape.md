# Reading Claude Code on E-Ink: the TUI / scrolling landscape and where we build

**Date:** 2026-07-07 · **Author:** Claude (synthesis of three research agents + primary-source verification)
**Audience note:** written to be read cover-to-cover by someone technical but not a terminal-internals specialist. Jargon is defined the first time it appears.

---

## 0. The one-sentence reframe

**You don't have to build a pager — Claude Code already ships one; the custom work shrinks to making the panel refresh *cleanly* when that pager (or the terminal) turns a page.**

Almost all of your three pain points — (1) reviewing a long task's thinking, (2) a single response too tall for the screen, (3) pickers shrinking the view — are addressable by **configuration** you can toggle *tonight*, before I touch a line of literm's C++. The C++ work then becomes a small, well-scoped "e-ink polish" layer, not a from-scratch reader.

---

## 1. How a terminal actually draws — the mental model you need

Everything downstream depends on four ideas. They're simple once named.

**a) Two screens: the notebook and the whiteboard.**
A terminal has two display surfaces:
- The **primary screen** is a *notebook*: text is written at the bottom, and as new lines come in, old ones scroll up and are **kept in scrollback** (history you can scroll back through). `ls`, build logs, a normal shell — all notebook.
- The **alternate screen** ("alt-screen") is a *whiteboard*: a program wipes it, draws a fixed picture, and erases/redraws in place. When it quits, the whiteboard is wiped and your notebook reappears untouched. `vim`, `htop`, `less` all use the whiteboard. **Crucially, the whiteboard has no scrollback** — there is no "up," only the current picture. (Switched via the escape code `ESC[?1049h`/`l`.)

This is the root of your problem: **an alt-screen app's history lives inside the app, invisible to the terminal and to tmux.** tmux's copy-mode can only page the *notebook*. It literally cannot page a whiteboard app's past frames — they were never sent to it.

**b) Stream vs. paint.** A "streaming" program appends to the notebook (history is free). A "painting" program (a full-screen TUI) redraws a fixed grid by moving the cursor around (`ESC[row;colH`). Same distinction, different words.

**c) Jump-scroll vs. smooth-scroll — a 40-year-old idea that is *exactly* your e-ink lever.** When output arrives faster than the screen can draw, `xterm` has always had a choice: **smooth scroll** (move one line at a time, pretty, slow) or **jump scroll** (leap many lines at once, one redraw). xterm's own manual says *"jump scrolling is strongly recommended… it makes xterm much faster."* There's even a `fastScroll` mode that **defers drawing during bursts** and repaints once. Jump-scroll taken to its limit *is* page-turning — which is what e-ink wants.

**d) Synchronized output (a.k.a. "DEC mode 2026") — atomic frames.** A modern protocol: an app wraps a frame in `ESC[?2026h … ESC[?2026l`. Between those markers the terminal keeps *reading* input but **freezes the visible image**, then swaps to the finished frame in one shot. No half-drawn frames, no tearing. It maps *perfectly* onto e-ink: "hold the panel, accumulate the whole frame, do exactly one waveform update." **Claude Code emits this automatically over tmux 3.4+.** (More on why that matters in §5.)

---

## 2. Why e-ink specifically makes this hard

E-ink changes a pixel by physically dragging charged pigment through fluid under a multi-step voltage **waveform** — hundreds of milliseconds (≈350 ms mono, up to ~1.5 s for best color on your Gallery-3 panel). So:
- **Continuous scrolling is the enemy.** It asks the panel to redraw every row on every line-feed, far faster than pigment settles → lag, smear, and **ghosting** (faint remnants of the last image).
- **Discrete paging is the friend.** Advance a whole screen at once → one clean repaint per interaction, like turning a page in a book.
- **Partial vs. full refresh.** Update only the changed rectangle with a fast, low-ghost waveform (mono/"DU") for most changes; do an occasional **full GC16 flash** to wipe accumulated ghosting. Your Move exposes this *per rectangle* (`EPContentMap::setTypeForRect(rect, Mono|FastGrayscale|Color)` — see `docs/DISPLAY-INTERNALS.md` Parts F–G).
- **Mono while moving.** Color waveforms full-flash; mono doesn't. Staying monochrome during motion is the single biggest calmness win.

Prior art all says the same thing (KindleBerry Pi, PaperTTY, the Kindle "page refresh" setting): **page, don't scroll; coalesce redraws; flash occasionally to clear ghosts.**

---

## 3. Where Claude Code fits — and the levers you *already own*

Here's the correction to something I told you earlier (I was imprecise): **Claude Code is not inherently an alt-screen app.** It has two renderers:

| Renderer | Screen | Scrollback? | How you get it |
|---|---|---|---|
| **Classic** (historical default) | Notebook (primary) | **Yes** — tmux copy-mode + `Cmd+f` work | `CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN=1` or `/tui default` |
| **Fullscreen** (opt-in research preview, v2.1.89+) | Whiteboard (alt) | No native scrollback, but has a built-in pager | `/tui fullscreen` or `CLAUDE_CODE_NO_FLICKER=1` |

Your device showed `alt=1`, so **your sessions are currently in fullscreen mode** (you enabled it, or they're attached/background sessions, which are always fullscreen). That's a *choice*, and it gives you two near-opposite native paths:

**Fullscreen mode's built-in tools (all confirmed in the official docs):**
- **`Ctrl+O` = transcript mode**, a real `less`-style pager over the *entire* conversation (not just your 24 rows): `Space`/`b` = **full page**, `Ctrl+U`/`Ctrl+D` = half page, `g`/`G` = top/bottom, `/` = search, `n`/`N` = next/prev match. **Every keypress is a discrete jump — the e-ink-ideal interaction, already implemented.** This is the direct answer to pain points #1 and #2.
- **`[`** (inside transcript mode) **dumps the whole conversation into the terminal's native scrollback** as plain expanded text → now tmux copy-mode and search can page it. The bridge back to tmux you thought didn't exist.
- **`v`** opens the whole conversation in `$EDITOR`.
- **`/focus`** — a quieter view: just your last prompt, one-line tool-call summaries, and the final response. Excellent on a 24-row screen.
- Input box **stays pinned at the bottom** (kills the "input jumps as it types" flicker — likely your "doubling").
- Scroll keys `PgUp`/`PgDn` (half-screen) and `Ctrl+Home`/`Ctrl+End`; **scroll actions are rebindable**, including full-page variants with no default binding — so we can bind clean page-turns to comfortable keys.

**Classic mode** instead gives you the whole conversation in **tmux scrollback**, pageable with copy-mode (and our e-ink page-bindings). Cost: the streaming "live region" repaints as Claude types, and the input line moves.

**Config knobs (verified real):** `CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN`, `CLAUDE_CODE_NO_FLICKER`, `CLAUDE_CODE_DISABLE_MOUSE` (keep native selection over SSH), `CLAUDE_CODE_SCROLL_SPEED` + `/scroll-speed`, `wheelScrollAccelerationEnabled: false`, `CLAUDE_CODE_ALT_SCREEN_FULL_REPAINT=1` (force full repaints — worth an e-ink test), Auto-scroll off in `/config`.
**Flagged as unverified:** `prefersReducedMotion` (agent-claimed, *not* in the docs — don't rely on it), and exact settings.json key names beyond what the docs name.

**Pickers/dialogs (#3):** in fullscreen they scroll into view automatically and are mouse-clickable; the residual e-ink cost is just the region repaint, which the mono-waveform work (§6) keeps cheap. Mostly a non-problem once mouse events reach literm (`set -g mouse on`).

---

## 4. How the competitors compare (and what to steal)

| Tool | Default screen | Framework | Long-output model | Calm-mode escape hatch |
|---|---|---|---|---|
| **Claude Code** | Classic=notebook / Fullscreen=whiteboard | Ink (React) | tmux scrollback *or* `Ctrl+O` pager | `-p --output-format stream-json` |
| **Codex CLI** | Whiteboard | ratatui (Rust), repaints every frame | in-app only; `--no-alt-screen` still no scrollback | `codex exec --json -o file` |
| **Gemini CLI** | **Notebook (inline) by default** | Ink | native scrollback (buggy in long sessions) | `-p` headless, `--output-format json` |
| **Aider** ⭐ | **Notebook, never alt-screen** | prompt_toolkit | native scrollback / tmux copy-mode | **`--no-stream`** (one atomic block!) + `--no-pretty` |
| opencode / Crush | Whiteboard | Bubble Tea (Go) | in-app only | `crush run` / pipe modes |
| Amp | Whiteboard (pixel grid) | custom | in-app only | `-x` execute, `--stream-json` |

Two things worth stealing:
1. **Aider is the e-ink standout.** It never uses the whiteboard, *and* `--no-stream` renders each reply as **one finished block = one clean refresh** while staying interactive. If Claude's renderers don't feel calm enough, Aider-as-front-end is the reference model. Worth a real trial.
2. **The most powerful custom idea: render a `--stream-json` event stream *yourself*.** Claude/Codex/Gemini/Amp all expose the agent as structured events. A tiny PADD-side renderer could buffer a whole turn and emit **one e-ink page at a time**, never mid-token — fully decoupling the agent from the display. High effort, but it's the "as native as possible" ceiling.

---

## 5. The custom build menu, ranked (grounded in what we can actually ship)

We can recompile literm (proven — the color patch is already deployed) and control tmux + the remote shell. Ranked by *impact on your three pains × feasibility*:

**① Flip the config first — zero code.** Pick a posture and live in it for a day:
- **(a) Classic renderer** → full tmux copy-mode paging of everything. Simplest e-ink story; best for a *reading* device. Cost: streaming live-region flicker.
- **(b) Fullscreen + `Ctrl+O`/`PgUp`/`[`** → built-in pager, pinned input, atomic frames over tmux. Cost: scrollback only via `[`.
  *This alone likely makes #1 and #2 livable.* **Do this tonight and tell me which flickers less on the panel.**

**② Teach literm DEC-2026 synchronized output + jump-scroll/coalesce — the flagship build (moderate C++).**
Claude Code *already emits* `ESC[?2026h/l` over tmux 3.4+, but **I verified literm ignores it** (falls through `handleMode()` → "unhandled DEC private mode", terminal.cpp:1023–1070). Add a case for 2026 that **holds the panel between the markers and does one waveform update per frame**; and for apps that don't use 2026, coalesce line-feeds over ~120–250 ms and jump-scroll. This converts Claude's streaming from a flickery crawl into **atomic single-refresh frames**. Biggest *calmness* win; the hook point is now known and small.

**③ Hybrid waveform: mono-fast while streaming, one GC16 flash on idle, pin the composer in its own mono rectangle (moderate–hard).**
Uses the per-rect `EPScreenModeItem`/`EPContentMap` lever from DISPLAY-INTERNALS G (via the `literm-swap.sh` rebuild route, which sidesteps the qmldiff hashtab snag we already hit). This *multiplies* ②'s benefit and is the same subsystem as the color-refresh "Polaroid develop" idea we scoped earlier. **②+③ together are the coherent literm project.**

**Skip / de-prioritize:** a literm "freeze-and-page" mode (largely redundant with `Ctrl+O`); a JSONL-transcript "e-book" reader (mostly duplicates `Ctrl+O`+`v`/`$EDITOR` — revisit only as a delight feature); intercept-the-pty-and-rebuild-a-terminal (enormous, dominated by ②+③).

---

## 6. Recommended path

1. **Tonight, no build:** switch a session to **classic renderer** (`CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN=1`) and try paging long output with tmux copy-mode; then switch to **fullscreen** (`/tui fullscreen`) and try `Ctrl+O` + `Space`/`b`. Decide which *feels* calmer on the actual panel. Also try `CLAUDE_CODE_ALT_SCREEN_FULL_REPAINT=1` in fullscreen (may cut ghosting). This is data we can't get any other way.
2. **Then the literm flagship:** build **② (DEC-2026 + jump-scroll)**. It's the highest-leverage custom work and it's now well-scoped (I know exactly where it goes).
3. **Layer ③ (hybrid mono/color waveform)** on top — same rebuild loop, and it merges with the color-refresh-on-idle feature.
4. **Park** the transcript e-book and pty-reader unless a specific itch survives 1–3.

The through-line: **let Claude Code and the terminal decide *what* page to show; make literm + the panel show it in one clean waveform.** That's the most native, least-custom way to hit your goal.

---

## 7. Trust notes (confirmed vs. unverified)

- **CONFIRMED against primary docs / source I read myself:** the two-renderer model and both toggles; `Ctrl+O` transcript pager incl. `Space`/`b`/`Ctrl+U`/`Ctrl+D`/`g`/`G`/`/`, `[` dump-to-scrollback, `v` editor; `PgUp`/`PgDn`/`Ctrl+Home`/`End`; `/focus`; `CLAUDE_CODE_ALT_SCREEN_FULL_REPAINT` / `DISABLE_ALTERNATE_SCREEN` / `DISABLE_MOUSE` / `SCROLL_SPEED`; auto DEC-2026 on tmux 3.4+ (v2.1.200+); **literm currently ignores DEC-2026** (source-verified); literm *does* handle alt-screen 1049.
- **UNVERIFIED / treat with caution:** `prefersReducedMotion` (not in docs — likely not real); exact settings.json key names beyond documented ones; opencode's non-interactive flags; the "fast-agent OSC 133" technique (single source).

---

## 8. Sources

Claude Code fullscreen/rendering: https://code.claude.com/docs/en/fullscreen · env vars: https://code.claude.com/docs/en/env-vars · sessions/JSONL: https://code.claude.com/docs/en/sessions · headless: https://code.claude.com/docs/en/headless
Claude Code flicker / DEC-2026 issue: https://github.com/anthropics/claude-code/issues/37283 · alt-screen breaks scrollback: https://github.com/anthropics/claude-code/issues/67289
Synchronized output (DEC 2026) spec: https://gist.github.com/christianparpart/d8a62cc1ab659194337d73e399004036 · tmux passthrough PR: https://github.com/tmux/tmux/pull/4744
Alt-screen (mode 1049): https://terminalguide.namepad.de/mode/p47/ · xterm jumpScroll/fastScroll: https://www.xfree86.org/4.0.3/xterm.1.html · tmux(1): https://man7.org/linux/man-pages/man1/tmux.1.html
Codex CLI: https://developers.openai.com/codex/cli/reference · `--no-alt-screen` still no scrollback: https://github.com/openai/codex/issues/10331
Gemini CLI inline-by-default: https://github.com/google-gemini/gemini-cli/pull/13623 · headless: https://geminicli.com/docs/cli/headless
Aider options (`--no-stream`/`--no-pretty`): https://aider.chat/docs/config/options.html · Amp: https://ampcode.com/manual
E-ink: PaperTTY https://github.com/joukos/PaperTTY · KindleBerry Pi https://ponnuki.net/2012/09/kindleberry-pi/ · ghosting https://viwoods.com/blogs/paper-tablet/e-ink-ghosting-explained
Repo cross-refs: `docs/DISPLAY-INTERNALS.md` (Parts F–G: per-rect waveform lever), `patches/literm-eink-colourtable.patch` (recompile precedent).
