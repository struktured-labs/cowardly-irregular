#!/bin/bash
# Append a decision to the Cowir decision log and push it.
# Usage: log_decision.sh LANE AREA DECISION VALUE WHY REF REVERT
set -euo pipefail
if [ $# -lt 7 ]; then echo "usage: $0 LANE AREA DECISION VALUE WHY REF REVERT" >&2; exit 2; fi
REPO="${COWIR_DECISIONS_DIR:-$HOME/projects/cowir-decisions}"
cd "$REPO"
# Serialize concurrent lanes sharing one checkout (pull/commit/push raced, intercom 31717).
exec 9>"$REPO/.git/log_decision.lock"
flock -w 120 9
git pull -q --rebase origin main || true
python3 - "$@" <<'PY'
import json,sys,datetime
lane,area,decision,value,why,ref,revert=sys.argv[1:8]
p='decisions.json'
d=json.load(open(p))
d.append({"date":datetime.datetime.now().strftime("%Y-%m-%d %H:%M %Z").strip(),"lane":lane,"area":area,"decision":decision,"value":value,"why":why,"ref":ref,"revert":revert})
json.dump(d,open(p,'w'),indent=1,ensure_ascii=False)
open(p,'a').write("\n")
PY
git add decisions.json
git commit -q -m "decision: $1/$2: $3"
for i in 1 2 3; do git push -q origin HEAD:main && break || { git pull -q --rebase origin main; }; done
echo "logged: $1/$2: $3"
