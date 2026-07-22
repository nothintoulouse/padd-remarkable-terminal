#!/usr/bin/env bash
# drop-pdf-to-remarkable.sh — put a PDF into the STOCK xochitl library on PADD
# so it shows up in the native UI (Phase 8d). Generates the UUID sidecar set
# (.pdf/.metadata/.content/.pagedata), deploys over Tailscale SSH, and restarts
# xochitl so it indexes the new doc.
#
# Usage:
#   drop-pdf-to-remarkable.sh <file.pdf> [visibleName] [zoomMode] [parentUUID]
#
#   visibleName  display name in the library      (default: PDF basename, no ext)
#   zoomMode     bestFit|fitToHeight|fitToWidth|customFit
#                (default: auto — fitToHeight for landscape pages so the whole
#                 page is visible, fitToWidth for portrait)
#   parentUUID   folder UUID to place it in        (default: "" = main folder)
#
# Runs on the remote host. Reaches the device via `ssh root@padd` (Tailscale SSH);
# falls back to USB `root@10.11.99.1` if the tailnet host is unreachable.
# Reversible: a dropped doc is just a UUID set — delete those files to remove it.
set -euo pipefail

SRC="${1:?usage: drop-pdf-to-remarkable.sh <file.pdf> [name] [zoomMode] [parentUUID]}"
[ -f "$SRC" ] || { echo "not a file: $SRC" >&2; exit 1; }
NAME="${2:-$(basename "$SRC" .pdf)}"
ZOOM="${3:-}"          # empty = auto-pick from page orientation
PARENT="${4:-}"
XDIR="/home/root/.local/share/remarkable/xochitl"

# --- pick a reachable device host ---
HOST=""
for h in padd 10.11.99.1; do
  if ssh -o ConnectTimeout=8 -o BatchMode=yes "root@$h" true 2>/dev/null; then HOST="root@$h"; break; fi
done
[ -n "$HOST" ] || { echo "device unreachable (tried padd, 10.11.99.1)" >&2; exit 1; }
echo "device: $HOST"

# --- stage locally ---
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
UUID="$(uuidgen | tr 'A-Z' 'a-z')"
command -v brctl >/dev/null 2>&1 && brctl download "$SRC" >/dev/null 2>&1 || true  # materialize iCloud
cp "$SRC" "$WORK/$UUID.pdf"
SIZE="$(stat -f%z "$WORK/$UUID.pdf" 2>/dev/null || stat -c%s "$WORK/$UUID.pdf")"

# --- page count: mdls (macOS Spotlight) -> /Count in PDF -> /Type/Page -> 1 ---
N="$(mdls -name kMDItemNumberOfPages -raw "$WORK/$UUID.pdf" 2>/dev/null || true)"
case "$N" in ''|*[!0-9]*) N="";; esac

python3 - "$WORK" "$UUID" "$SIZE" "${N:-0}" "$WORK/$UUID.pdf" "$NAME" "$ZOOM" "$PARENT" <<'PY'
import sys, os, json, uuid, re, time
d,u,size,n,pdf,name,zoom,parent = sys.argv[1:9]
size=int(size); n=int(n)
raw=open(pdf,'rb').read()
if n==0:
    counts=[int(x) for x in re.findall(rb'/Count\s+(\d+)', raw)]
    n = max(counts) if counts else (len(re.findall(rb'/Type\s*/Page[^s]', raw)) or 1)

def first_page_size():
    """(w,h) of page 1 as displayed. /Rotate 90|270 swaps the MediaBox axes, so a
    landscape box rotated upright really shows as portrait. None if undetectable."""
    try:
        from pypdf import PdfReader
        p = PdfReader(pdf).pages[0]
        w, h = float(p.mediabox.width), float(p.mediabox.height)
        try:    rot = int(p.rotation or 0)
        except Exception: rot = int(p.get('/Rotate', 0) or 0)
    except Exception:
        m = re.search(rb'/MediaBox\s*\[\s*([\d.eE+-]+)\s+([\d.eE+-]+)\s+([\d.eE+-]+)\s+([\d.eE+-]+)\s*\]', raw)
        if not m: return None
        x0, y0, x1, y1 = (float(g) for g in m.groups())
        w, h = abs(x1 - x0), abs(y1 - y0)
        r = re.search(rb'/Rotate\s+(-?\d+)', raw)
        rot = int(r.group(1)) if r else 0
    if w <= 0 or h <= 0: return None
    if rot % 180 == 90: w, h = h, w
    return w, h

dims = first_page_size()
landscape = bool(dims and dims[0] > dims[1])
orientation = "landscape" if landscape else "portrait"
if not zoom:
    # landscape -> fitToHeight so the full page fits the screen rather than
    # overflowing vertically at full width.
    zoom = "fitToHeight" if landscape else "fitToWidth"
    how = "auto"
else:
    how = "explicit"
now=str(int(time.time()*1000))
pages=[str(uuid.uuid4()) for _ in range(n)]
meta={"createdTime":now,"lastModified":now,"lastOpened":now,"lastOpenedPage":0,"new":True,
 "parent":parent,"pinned":False,"source":"","type":"DocumentType","visibleName":name}
content={"coverPageNumber":0,"documentMetadata":{},"extraMetadata":{},"fileType":"pdf","fontName":"",
 "formatVersion":1,"lineHeight":-1,"orientation":orientation,"originalPageCount":n,"pageCount":n,
 "pageTags":[],"pages":pages,"redirectionPageMap":list(range(n)),"sizeInBytes":str(size),"tags":[],
 "textAlignment":"justify","textScale":1,"zoomMode":zoom}
open(os.path.join(d,u+".metadata"),"w").write(json.dumps(meta,indent=4))
open(os.path.join(d,u+".content"),"w").write(json.dumps(content,indent=4))
open(os.path.join(d,u+".pagedata"),"w").write("".join("Blank\n" for _ in range(n)))
for ext in (".pdf",".metadata",".content",".pagedata"): os.chmod(os.path.join(d,u+ext),0o644)
geom = f"{dims[0]:.0f}x{dims[1]:.0f}pt {orientation}" if dims else "size unknown -> assumed portrait"
print(f"staged '{name}'  uuid={u}  pages={n}  parent={parent or '(main)'}")
print(f"  page 1: {geom}  ->  zoom={zoom} ({how})")
PY

# --- deploy + index ---
tar -C "$WORK" -cf - "$UUID.pdf" "$UUID.metadata" "$UUID.content" "$UUID.pagedata" \
  | ssh -o BatchMode=yes "$HOST" "tar -C '$XDIR' -xf - && chown root:root '$XDIR/$UUID.'* && echo deployed"
echo "restarting xochitl to index (this briefly closes literm on the device)…"
ssh -o BatchMode=yes "$HOST" "systemctl restart xochitl"
for i in $(seq 1 10); do
  P="$(ssh -o ConnectTimeout=8 -o BatchMode=yes "$HOST" 'pidof xochitl' 2>/dev/null || true)"
  [ -n "$P" ] && { echo "xochitl back (pid $P)"; break; }
  sleep 1
done
echo "done — '$NAME' is in the $( [ -z "$PARENT" ] && echo 'main folder' || echo 'folder '"$PARENT") (uuid $UUID)"
echo "undo: ssh $HOST 'rm $XDIR/$UUID.* ; rm -rf $XDIR/$UUID.thumbnails' && restart xochitl"
