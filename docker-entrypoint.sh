#!/bin/sh
set -e

# Strip surrounding quotes (Portainer / some runtimes pass them literally)
strip_quotes() { echo "$1" | sed 's/^["'\'']*//;s/["'\'']*$//'; }

PYMON_SERVER=$(strip_quotes "${PYMON_SERVER:-}")
PYMON_AGENTID=$(strip_quotes "${PYMON_AGENTID:-}")
PYMON_API_KEY=$(strip_quotes "${PYMON_API_KEY:-}")

if [ -z "$PYMON_SERVER" ] || [ -z "$PYMON_AGENTID" ] || [ -z "$PYMON_API_KEY" ]; then
    echo "ERROR: PYMON_SERVER, PYMON_AGENTID and PYMON_API_KEY are required." >&2
    exit 1
fi

echo "pymon-agent: server=${PYMON_SERVER} agentid=${PYMON_AGENTID}"

# agent.py steckt bewusst NICHT im Image. Kanonisch ist pymon-server/agent.py: der Server
# hasht sie (GET /agent/version) und liefert sie aus (GET /agent/download). Eine zweite Kopie
# hier ist zuletzt drei Monate lang still auseinandergelaufen (Karte t_eba50359), deshalb holt
# der Container sie beim Start ueber denselben Endpunkt, den auch install.sh fuer die uebrigen
# Agenten benutzt. Der Endpunkt braucht keine Auth (bewusst oeffentlich).
# Endlosschleife statt Abbruch: ohne den Server kann der Agent ohnehin nichts tun, und ein
# restartender Task wuerde die Ursache nur im Log verstecken.
AGENT_PATH="${AGENT_PATH:-/app/agent.py}"
AGENT_URL="${PYMON_SERVER%/}/agent/download"

while :; do
    if python -c '
import sys, urllib.request

url, dest = sys.argv[1], sys.argv[2] + ".tmp"
try:
    with urllib.request.urlopen(url, timeout=30) as resp:
        src = resp.read().decode("utf-8")
    compile(src, "agent.py", "exec")   # faengt halbe Downloads und Fehlerseiten ab
    with open(dest, "w", encoding="utf-8") as fh:
        fh.write(src)
except Exception as exc:
    sys.stderr.write("agent download failed: %s\n" % exc)
    sys.exit(1)
' "$AGENT_URL" "$AGENT_PATH"
    then
        mv "${AGENT_PATH}.tmp" "$AGENT_PATH"
        echo "pymon-agent: agent.py geladen von ${AGENT_URL} ($(wc -c < "$AGENT_PATH") Bytes)"
        break
    fi
    echo "pymon-agent: ${AGENT_URL} nicht erreichbar, neuer Versuch in 10 s" >&2
    sleep 10
done

exec python -u "$AGENT_PATH" \
    --server   "$PYMON_SERVER" \
    --agentid  "$PYMON_AGENTID" \
    --api-key  "$PYMON_API_KEY"
