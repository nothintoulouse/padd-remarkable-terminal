#!/bin/sh
# PADD — deploy the e-ink-patched literm.so + auto-dial launcher TO THE DEVICE.
# RUN THIS ON THE reMarkable (rMPPM), from a literm local shell or SSH.
#
# The device can only INITIATE connections (tailscale userspace networking), so
# this PULLS the artifact from the remote host over the proven dropbear-over-tailnet
# path. It backs up the current literm.so, stages + size-checks the new one,
# swaps it in, and then STOPS — it prints the `xovi/start` restart command for
# you to run yourself (restarting xochitl reloads the whole UI; do it with eyes on).
#
# Success after restart: relaunch literm from AppLoad, connect, and confirm bold
# text (prompt / TUI headers) renders BLACK not grey; attach `main` and see it
# high-contrast; `ls` still shows blue/red tones.
set -eu

TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock
SF="${REMOTE_HOST:?set REMOTE_HOST (tailnet IP or MagicDNS name of your always-on host)}"
SFUSER="${REMOTE_USER:?set REMOTE_USER (login on the remote host)}"
KEY=/home/root/.ssh/id_dropbear
SRC="${LITERM_SO_PATH:?set LITERM_SO_PATH — path to your locally built literm-aarch64-eink.so on the remote host; this repo ships no binary, see scripts/build-literm.sh}"
EXPECT_SIZE=3249696

EXTDIR=/home/root/xovi/extensions.d
LIVE=$EXTDIR/literm.so
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo manual)

echo ">> ensuring tailscaled is up"
"$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1 || {
  nohup "$TS/tailscaled" --tun=userspace-networking --state="$TS/tailscaled.state" \
        --statedir="$TS/ts-state" --socket="$SOCK" >>"$TS/tailscaled.log" 2>&1 &
  i=0; while [ $i -lt 12 ] && ! "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; do sleep 1; i=$((i+1)); done
}

echo ">> pulling patched literm.so from the remote host"
dbclient -y -i "$KEY" -J "$TS/tailscale --socket=$SOCK nc $SF 22" -l "$SFUSER" "$SF" \
  "cat $SRC" > /home/root/literm.so.new

GOT=$(wc -c < /home/root/literm.so.new | tr -d ' ')
echo ">> pulled $GOT bytes (expected $EXPECT_SIZE)"
[ "$GOT" = "$EXPECT_SIZE" ] || { echo "!! size mismatch — aborting, not swapping"; exit 2; }

# CRITICAL: back up OUTSIDE extensions.d. XOVI loads EVERY .so in extensions.d,
# so a literm.so.bak-* left there is loaded as a SECOND "literm" extension and
# XOVI aborts injection with "[F] Extension literm has been processed more than
# once!" -> AppLoad never appears. Keep backups in /home/root/literm-backups/.
BAKDIR=/home/root/literm-backups
BAK="$BAKDIR/literm.so.bak-$STAMP"
mkdir -p "$BAKDIR"
echo ">> backing up current literm.so -> $BAK"
cp "$LIVE" "$BAK"

echo ">> also pulling the auto-dial launcher (launch.sh)"
dbclient -y -i "$KEY" -J "$TS/tailscale --socket=$SOCK nc $SF 22" -l "$SFUSER" "$SF" \
  "cat ${LITERM_LAUNCH_PATH:?set LITERM_LAUNCH_PATH}" > /home/root/.config/literm/launch.sh
chmod +x /home/root/.config/literm/launch.sh

echo ">> swapping in patched literm.so"
mv /home/root/literm.so.new "$LIVE"
chmod 755 "$LIVE"

cat <<EOF

>> STAGED (not live yet — literm.so loads when xochitl (re)starts).
>> Backup of the stock .so: $BAK   (OUTSIDE extensions.d on purpose)
>>
>> DO NOT run the restart from THIS literm shell — xovi/debug and xovi/start both
>> restart xochitl, which is what hosts literm, so your shell would die mid-command
>> (this is exactly what stranded us on 2026-07-07). Restart from a SEPARATE shell.
>>
>> RECOMMENDED — drive the gate + restart OVER SSH (device USB-linked to a Mac):
>>   from the remote host:  ssh usb-host "ssh root@10.11.99.1 'sh -s'" < scripts/gate-and-start.sh
>>   (that helper runs xovi/debug, checks the log for '[F]'/panic, and only then
>>    kills debug and runs xovi/start — see below.)
>>
>> GATE + START logic (run from SSH, NOT device literm):
>>   : > /tmp/gate.log
>>   setsid /home/root/xovi/debug > /tmp/gate.log 2>&1 & ; sleep 12
>>   grep -iE '\[F\]|panic|processed more than once' /tmp/gate.log   # must be EMPTY
>>   grep -iE 'Loaded external Terminal|AppLoad' /tmp/gate.log       # must PRINT
>>   # CLEAN -> commit:
>>   pkill -f xovi/debug; kill \$(pidof xochitl); sleep 3; setsid /home/root/xovi/start >/tmp/xovistart.log 2>&1 &
>>   # NOT clean -> roll back:
>>   pkill -f xovi/debug; cp "$BAK" "$LIVE"; setsid /home/root/xovi/start >/tmp/xovistart.log 2>&1 &
>>
>> Then look at the device: AppLoad in sidebar, open literm, bold text BLACK not
>> grey, 'ls' keeps blue/red tones, new single-key session menu.
EOF
