#!/usr/bin/env bash
# Pizza O'Clock Connect IQ build script
#
# Usage:
#   ./build.sh                 # build for the default device (fr965) -> bin/pizzaoclock.prg
#   ./build.sh <device>        # build for the given device, e.g. ./build.sh venu3
#   ./build.sh products        # set manifest products = every downloaded device that supports
#                              #   watch faces on Connect IQ 3.0 or later
#   ./build.sh all             # build every product in manifest.xml -> bin/<device>/pizzaoclock.prg
#   CIQ_KEY=<store key> ./build.sh export
#                              # build the store package -> bin/pizzaoclock.iq
#   ./build.sh run [device]    # build, then run in the simulator
#
# Environment overrides:
#   CIQ_SDK  path to Connect IQ SDK (default: from ~/.Garmin/ConnectIQ/current-sdk.cfg)
#   CIQ_KEY  developer key (default: ~/.Garmin/ConnectIQ/developer_key.der). export needs it set
#            explicitly: every store version must be signed with the same key.
set -euo pipefail

cd "$(dirname "$0")"

CIQ_HOME="$HOME/.Garmin/ConnectIQ"
CIQ_SDK="${CIQ_SDK:-$(cat "$CIQ_HOME/current-sdk.cfg" 2>/dev/null | tr -d '\n')}"
KEY_GIVEN="${CIQ_KEY:-}"
CIQ_KEY="${CIQ_KEY:-$CIQ_HOME/developer_key.der}"
MONKEYC="$CIQ_SDK/bin/monkeyc"
APP=pizzaoclock

[ -x "$MONKEYC" ] || { echo "monkeyc not found (CIQ_SDK=$CIQ_SDK)"; exit 1; }
[ -f "$CIQ_KEY" ] || { echo "developer key not found: $CIQ_KEY"; exit 1; }

products() { grep -o '<iq:product id="[^"]*"' manifest.xml | sed 's/.*id="//;s/"//'; }

build_one() {
    local dev="$1" out="$2"
    mkdir -p "$(dirname "$out")"
    "$MONKEYC" -f monkey.jungle -d "$dev" -o "$out" -y "$CIQ_KEY" -w
}

cmd="${1:-fr965}"
case "$cmd" in
    products)
        # Rewrite <iq:products> in manifest.xml with every downloaded device whose
        # compiler.json lists the "watchFace" app type and that runs Connect IQ 3.0+.
        python3 -I - "$CIQ_HOME/Devices" manifest.xml <<'PY'
import json, os, re, sys
devdir, manifest = sys.argv[1], sys.argv[2]
ids, old = [], []
for d in sorted(os.listdir(devdir)):
    f = os.path.join(devdir, d, "compiler.json")
    if not os.path.isfile(f):
        continue
    c = json.load(open(f))
    if not any(a.get("type") == "watchFace" for a in c.get("appTypes", [])):
        continue
    vers = [[int(x) for x in p.get("connectIQVersion", "0").split(".")] for p in c.get("partNumbers", [])]
    (ids if vers and max(vers) >= [3, 0] else old).append(c.get("deviceId", d))
s = open(manifest).read()
block = "<iq:products>\n" + "".join(f'            <iq:product id="{i}"/>\n' for i in ids) + "        </iq:products>"
s = re.sub(r"<iq:products>.*?</iq:products>", block, s, flags=re.S)
open(manifest, "w").write(s)
print(f"{len(ids)} watch-face devices written to {manifest} ({len(old)} older than CIQ 3.0 left out)")
PY
        ;;
    all)
        fail=()
        for dev in $(products); do
            echo "=== $dev ==="
            build_one "$dev" "bin/$dev/$APP.prg" || fail+=("$dev")
        done
        if [ ${#fail[@]} -gt 0 ]; then echo "FAILED: ${fail[*]}"; exit 1; fi
        echo "All products built."
        ;;
    export)
        [ -n "$KEY_GIVEN" ] || { echo "export: set CIQ_KEY to the store signing key"; exit 1; }
        mkdir -p bin
        "$MONKEYC" -f monkey.jungle -e -r -o "bin/$APP.iq" -y "$CIQ_KEY" -w
        ;;
    run)
        dev="${2:-fr965}"
        build_one "$dev" "bin/$APP.prg"
        pgrep -f "$CIQ_SDK/bin/simulator" >/dev/null || { "$CIQ_SDK/bin/connectiq" & sleep 5; }
        "$CIQ_SDK/bin/monkeydo" "bin/$APP.prg" "$dev"
        ;;
    *)
        build_one "$cmd" "bin/$APP.prg"
        ;;
esac
