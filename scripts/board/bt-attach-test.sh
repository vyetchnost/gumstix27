#!/bin/sh
# Run on the board: repeat overo-bluetooth.service's reset + attach N times and count how
# often hci0 comes up, to chase the first-attach-after-boot timeout.
#
#   sh bt-attach-test.sh [runs] [load]
#
# With "load", a CPU hog (yes > /dev/null) runs during the test, like a busy boot.
# Stops bluetooth and overo-bluetooth first (headphones disconnect). Afterwards:
#   systemctl start overo-bluetooth bluetooth
set -u
N=${1:-10}
LOAD=${2:-}

systemctl stop bluetooth overo-bluetooth 2>/dev/null
chip=$(basename /sys/devices/platform/68000000.ocp/49058000.gpio/gpiochip*)

uart() { grep -E '^1:' /proc/tty/driver/serial; }   # ttyS1 counters (tx, rx, fe, oe, ...)

hog=
if [ "$LOAD" = load ]; then
  yes > /dev/null &
  hog=$!
  echo "CPU hog running (pid $hog)"
fi

echo "before: $(uart)"
ok=0
i=1
while [ "$i" -le "$N" ]; do
  gpioset -t 20ms,0 -c "$chip" 4=0
  sleep 0.1
  hciattach -n -s 115200 /dev/ttyS1 csr 921600 flow > /dev/null 2>&1 &
  pid=$!
  res=FAIL
  t=0
  while [ "$t" -lt 20 ]; do                          # up to 10 s, like the service's check
    a=$(hciconfig hci0 2>/dev/null | grep -o 'BD Address: [0-9A-F:]*')
    if [ -n "$a" ] && [ "$a" != "BD Address: 00:00:00:00:00:00" ]; then res=ok; break; fi
    sleep 0.5
    t=$((t + 1))
  done
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  [ "$res" = ok ] && ok=$((ok + 1))
  echo "run $i: $res after ${t} checks"
  sleep 1
  i=$((i + 1))
done
echo "after:  $(uart)"
[ -n "$hog" ] && kill "$hog"
echo "$ok/$N attached${LOAD:+ (under load)}"
echo "kernel messages from the test:"
dmesg | grep -E 'hci0: (Opcode|command|hardware)' | tail -n 6
echo "restart with: systemctl start overo-bluetooth bluetooth"
