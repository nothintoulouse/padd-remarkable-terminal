#!/usr/bin/env bash
# fix-pdf-rotation.sh — detect and correct a sideways/upside-down PDF before it
# goes to the device. Phone and Google-Drive scans routinely land rotated 90°,
# which is miserable to read on e-ink.
#
# Usage:
#   fix-pdf-rotation.sh <file.pdf> [out.pdf]
#
#   out.pdf   where to write the corrected copy (default: a temp file; path is
#             printed on the last line as `OUT=<path>`). The INPUT IS NEVER
#             MODIFIED — the user's original download stays untouched.
#
# How: renders sample pages, asks tesseract OSD which way is up (majority vote
# across samples — one page can be near-blank and score badly), then applies the
# rotation with pypdf. Rotation is metadata (/Rotate); pixels are not resampled.
#
# Always prints PREVIEW=<png> of page 1 *as it will look on the device*. LOOK AT
# IT before deploying — OSD is good but not infallible, and landing 180° off is
# an easy, silent failure.
#
# If OSD can't read the page (blank / graphic-only), it says so, applies nothing,
# and still emits a preview — an unreadable page is not a reason to guess.
# Last two lines are always PREVIEW=<png> and OUT=<pdf>; OUT is the input path
# unchanged when no rotation was needed, so callers can just use OUT.
set -euo pipefail

SRC="${1:?usage: fix-pdf-rotation.sh <file.pdf> [out.pdf]}"
[ -f "$SRC" ] || { echo "not a file: $SRC" >&2; exit 1; }
OUT="${2:-}"

for t in pdftoppm pdfinfo tesseract python3; do
  command -v "$t" >/dev/null 2>&1 || { echo "missing dependency: $t" >&2; exit 1; }
done

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
command -v brctl >/dev/null 2>&1 && brctl download "$SRC" >/dev/null 2>&1 || true  # materialize iCloud

N="$(pdfinfo "$SRC" 2>/dev/null | awk '/^Pages:/{print $2}')"
case "$N" in ''|*[!0-9]*) N=1;; esac

# --- sample up to 3 pages spread through the doc, OSD each ---
PAGES="1"
[ "$N" -ge 3 ] && PAGES="1 $(( (N+1)/2 )) $N"
VOTES=""
for p in $PAGES; do
  pdftoppm -png -r 150 -gray -f "$p" -l "$p" "$SRC" "$WORK/s$p" >/dev/null 2>&1 || continue
  img="$(ls "$WORK/s$p"-*.png 2>/dev/null | head -1)"; [ -n "$img" ] || continue
  # "Rotate: N" = degrees clockwise to apply to make the page upright.
  r="$(tesseract "$img" - --psm 0 2>/dev/null | awk '/^Rotate:/{print $2}')" || true
  case "$r" in ''|*[!0-9]*) continue;; esac
  VOTES="$VOTES $r"
  echo "  page $p: rotate ${r}° to correct"
done

if [ -z "${VOTES// /}" ]; then
  echo "rotation: UNDETECTABLE (no OSD result — blank/graphic-only pages?)" >&2
  echo "  falling back to: no rotation. Eyeball the preview." >&2
  DEG=0; DETECT="undetectable"
else
  # majority vote; ties break toward the first (page-1) reading
  DEG="$(printf '%s\n' $VOTES | sort | uniq -c | sort -rn | awk 'NR==1{print $2}')"
  DETECT="osd"
fi

if [ "$DEG" = "0" ]; then
  echo "rotation: none needed (${DETECT})"
  RESULT="$SRC"
else
  [ -n "$OUT" ] || OUT="$WORK/corrected.pdf"
  # keep the corrected file alive past the trap if it's in WORK
  case "$OUT" in "$WORK"/*) OUT="$(dirname "$(mktemp -u)")/$(basename "${SRC%.pdf}")-rot${DEG}.pdf";; esac
  python3 - "$SRC" "$OUT" "$DEG" <<'PY'
import sys
from pypdf import PdfReader, PdfWriter
src, out, deg = sys.argv[1], sys.argv[2], int(sys.argv[3])
r = PdfReader(src); w = PdfWriter()
for p in r.pages:
    p.rotate(deg)          # clockwise, added to any existing /Rotate
    w.add_page(p)
with open(out, "wb") as f:
    w.write(f)
print(f"rotation: applied +{deg}° to {len(r.pages)} page(s) -> {out}")
PY
  RESULT="$OUT"
fi

# --- always leave a preview of page 1 as the device will show it ---
PREV="$(dirname "$(mktemp -u)")/$(basename "${SRC%.pdf}")-preview"
pdftoppm -png -r 70 -f 1 -l 1 "$RESULT" "$PREV" >/dev/null 2>&1 || true
PREVPNG="$(ls "$PREV"-*.png 2>/dev/null | head -1)"

echo "PREVIEW=${PREVPNG:-none}"
echo "OUT=$RESULT"
