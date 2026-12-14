#!/bin/bash
# Run the app in the Connect IQ simulator with your AirNow key built in.
#
#   scripts/sim.sh [device]      device defaults to fr265 (also: fr265s, fenix9pro51mm)
#   SIM_BUILD_ONLY=1 scripts/sim.sh   build without starting the app
#
# The key comes from local/apikey.txt, which git ignores. It is copied only
# into local/gen/ and bin/AqiWidget-sim-<device>.prg, both ignored too.
# Store builds use monkey.jungle and never contain the key.
set -euo pipefail
cd "$(dirname "$0")/.."
dev="${1:-fr265}"
keyfile=local/apikey.txt

if ! git check-ignore -q "$keyfile"; then
    echo "Refusing: $keyfile is not ignored by git." >&2; exit 1
fi
if [ ! -s "$keyfile" ]; then
    echo "Paste your AirNow API key into $keyfile first." >&2; exit 1
fi

# Write local/gen/properties/properties.xml with the key as apiKey's default.
# The key is read from the file here, never passed on a command line or printed.
mkdir -p local/gen/properties
python3 -I - "$keyfile" resources/properties/properties.xml local/gen/properties/properties.xml <<'PY'
import re, sys
key = open(sys.argv[1]).read().strip()
if not re.fullmatch(r"[A-Za-z0-9-]+", key):
    sys.exit("The key in local/apikey.txt has unexpected characters (expected letters, digits, dashes).")
src = open(sys.argv[2]).read()
if key in src:
    sys.exit("Refusing: the key is in resources/properties/properties.xml. Remove it from there.")
out, n = re.subn(r'(<property id="apiKey" type="string">)(</property>)', r"\g<1>" + key + r"\g<2>", src)
if n != 1:
    sys.exit("Couldn't find the empty apiKey property in resources/properties/properties.xml.")
open(sys.argv[3], "w").write(out)
PY

export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
out="bin/AqiWidget-sim-$dev.prg"
"$SDK/bin/monkeyc" -d "$dev" -f scripts/sim.jungle -o "$out" -y ~/Garmin/developer_key.der -w
[ -n "${SIM_BUILD_ONLY:-}" ] && exit 0
"$SDK/bin/monkeydo" "$out" "$dev" -a "bin/AqiWidget-sim-$dev-settings.json:GARMIN/Settings/AQIWIDGET-settings.json"
