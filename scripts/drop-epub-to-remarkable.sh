#!/usr/bin/env bash
# drop-epub-to-remarkable.sh — put an EPUB into the STOCK xochitl library on PADD
# so it shows up in the native UI and reflows in the reMarkable reader (font size,
# line height, margins are all adjustable — unlike a fixed-layout PDF). Sibling of
# drop-pdf-to-remarkable.sh; same deploy/index mechanism, epub-shaped sidecars.
#
# Usage:
#   drop-epub-to-remarkable.sh <file.epub> [visibleName] [zoomMode] [parentUUID]
#
#   visibleName  display name in the library      (default: EPUB basename, no ext)
#   zoomMode     bestFit|fitToHeight|fitToWidth|customFit  (default: bestFit)
#   parentUUID   folder UUID to place it in        (default: "" = main folder)
#
# Unlike the PDF path there are NO pre-generated page UUIDs: xochitl paginates an
# epub itself on first open (it rewrites .content + grows .pagedata then). At deploy
# we ship pageCount=0 / pages=[] / empty .pagedata and let the device do the rest.
#
# Runs on the remote host. Reaches the device via `ssh root@padd` (Tailscale SSH);
# falls back to USB `root@10.11.99.1` if the tailnet host is unreachable.
# Reversible: a dropped doc is just a UUID set — delete those files to remove it.
set -euo pipefail

SRC="${1:?usage: drop-epub-to-remarkable.sh <file.epub> [name] [zoomMode] [parentUUID]}"
[ -f "$SRC" ] || { echo "not a file: $SRC" >&2; exit 1; }
NAME="${2:-$(basename "$SRC" .epub)}"
ZOOM="${3:-bestFit}"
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
cp "$SRC" "$WORK/$UUID.epub"
SIZE="$(stat -f%z "$WORK/$UUID.epub" 2>/dev/null || stat -c%s "$WORK/$UUID.epub")"

python3 - "$WORK" "$UUID" "$SIZE" "$NAME" "$ZOOM" "$PARENT" <<'PY'
import sys, os, json, time
d,u,size,name,zoom,parent = sys.argv[1:7]
size=int(size)
now=str(int(time.time()*1000))
meta={"createdTime":now,"lastModified":now,"lastOpened":now,"lastOpenedPage":0,"new":True,
 "parent":parent,"pinned":False,"source":"","type":"DocumentType","visibleName":name}
# epub: device paginates on open, so ship an empty page set.
content={"coverPageNumber":-1,"documentMetadata":{},"extraMetadata":{},"fileType":"epub","fontName":"",
 "formatVersion":1,"lineHeight":100,"margins":100,"orientation":"portrait","originalPageCount":0,
 "pageCount":0,"pageTags":[],"pages":[],"redirectionPageMap":[],"sizeInBytes":str(size),"tags":[],
 "textAlignment":"justify","textScale":1,"zoomMode":zoom}
open(os.path.join(d,u+".metadata"),"w").write(json.dumps(meta,indent=4))
open(os.path.join(d,u+".content"),"w").write(json.dumps(content,indent=4))
open(os.path.join(d,u+".pagedata"),"w").write("")   # device fills this on first open
for ext in (".epub",".metadata",".content",".pagedata"): os.chmod(os.path.join(d,u+ext),0o644)
print(f"staged '{name}'  uuid={u}  fileType=epub  zoom={zoom}  parent={parent or '(main)'}")
PY

# --- deploy + index ---
tar -C "$WORK" -cf - "$UUID.epub" "$UUID.metadata" "$UUID.content" "$UUID.pagedata" \
  | ssh -o BatchMode=yes "$HOST" "tar -C '$XDIR' -xf - && chown root:root '$XDIR/$UUID.'* && echo deployed"
echo "restarting xochitl to index (this briefly closes literm on the device)…"
ssh -o BatchMode=yes "$HOST" "systemctl restart xochitl"
for i in $(seq 1 10); do
  P="$(ssh -o ConnectTimeout=8 -o BatchMode=yes "$HOST" 'pidof xochitl' 2>/dev/null || true)"
  [ -n "$P" ] && { echo "xochitl back (pid $P)"; break; }
  sleep 1
done
echo "done — '$NAME' is in the $( [ -z "$PARENT" ] && echo 'main folder' || echo 'folder '"$PARENT") (uuid $UUID)"
echo "undo: ssh $HOST 'rm $XDIR/$UUID.* ; rm -rf $XDIR/$UUID.thumbnails $XDIR/$UUID.epubindex' && restart xochitl"
