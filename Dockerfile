FROM python:3.12-slim

# ── System dependencies ───────────────────────────────────────────────────
# gcc    — psutil needs it on some platforms
# iputils-ping — ping plugin
RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc \
        iputils-ping \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# agent.py liegt bewusst NICHT im Repo/Image: kanonisch ist pymon-server/agent.py — der Server
# hasht sie (GET /agent/version) und liefert sie aus (GET /agent/download), jeder Agent zieht sie
# per Selbst-Update. Eine Kopie hier ist zuletzt drei Monate lang still auseinandergelaufen
# (Karte t_eba50359). docker-entrypoint.sh holt sie deshalb beim Container-Start.

# Downloaded plugins are stored here. Deliberately NO `VOLUME ["/app/plugins"]`:
# the container runs as a Swarm *service*, and a VOLUME declaration makes Docker
# create a fresh anonymous volume on every task start. Swarm drops it with the
# task only on a clean removal — after a rollout or node reboot they stay behind
# as orphans (17 dead volumes on docker13, 28.11.2026). The path needs no
# persistence at all: sync_plugins() re-fetches every plugin from the server on
# each start (GET /plugins, /plugins/<name>). Anyone who does want a persistent
# plugin dir mounts an explicit volume (see docker-compose.yml).
RUN mkdir -p plugins

# All config is passed at runtime — never bake credentials into the image.
# Required: PYMON_SERVER, PYMON_AGENTID, PYMON_API_KEY

COPY docker-entrypoint.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh

ENTRYPOINT ["/docker-entrypoint.sh"]
