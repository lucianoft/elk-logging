#!/bin/bash
# Reset completo e validacao do stack ELK
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

sed -i 's/\r$//' *.sh kibana/setup/*.sh elasticsearch/scripts/*.sh 2>/dev/null || true
chmod +x send-test-logs.sh validate-stack.sh 2>/dev/null || true

echo "=== 1/4 Removendo containers, volumes e imagens ==="
docker compose down -v --rmi all --remove-orphans

echo "=== 2/4 Subindo stack do zero ==="
docker compose up -d

echo "=== 3/4 Aguardando servicos (ate 6 min) ==="
for i in $(seq 1 36); do
    ES=$(docker inspect -f '{{.State.Health.Status}}' elasticsearch 2>/dev/null || echo missing)
    LS=$(docker inspect -f '{{.State.Health.Status}}' logstash 2>/dev/null || echo missing)
    KB=$(docker inspect -f '{{.State.Health.Status}}' kibana 2>/dev/null || echo missing)
    echo "[$i] ES=$ES LS=$LS KB=$KB"
    if [ "$ES" = "healthy" ] && [ "$LS" = "healthy" ]; then
        break
    fi
    sleep 10
done

echo "=== 4/4 Enviando logs de teste ==="
./send-test-logs.sh

echo ""
echo "=== Status final ==="
docker compose ps
echo ""
curl -sf -u elastic:Elastic123! "http://localhost:9200/_cat/indices?v" || true
