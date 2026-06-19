#!/bin/bash
set -e

echo "[kibana-entrypoint] Iniciando Kibana..."
/usr/local/bin/kibana-docker --allow-root &
KIBANA_PID=$!

echo "[kibana-entrypoint] Aguardando API do Kibana..."
until curl -sf http://localhost:5601/api/status >/dev/null 2>&1; do
    sleep 5
done

if [ ! -f /tmp/setup-completed ]; then
    echo "[kibana-entrypoint] Executando setup inicial (data views, dashboard)..."
    if /usr/local/bin/kibana-setup.sh; then
        touch /tmp/setup-completed
        echo "[kibana-entrypoint] Setup concluído."
    else
        echo "[kibana-entrypoint] Setup falhou — Kibana continuará rodando (rode kibana-setup.sh manualmente se necessário)."
        touch /tmp/setup-completed
    fi
else
    echo "[kibana-entrypoint] Setup já executado — pulando."
fi

wait "$KIBANA_PID"
