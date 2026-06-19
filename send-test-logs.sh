#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

load_env_file() {
    local file="$1"
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
        if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
            local key="${BASH_REMATCH[1]}"
            local value="${BASH_REMATCH[2]}"
            value="${value#"${value%%[![:space:]]*}"}"
            value="${value%"${value##*[![:space:]]}"}"
            if [[ "$value" =~ ^\".*\"$ ]]; then
                value="${value:1:${#value}-2}"
            elif [[ "$value" =~ ^\'.*\'$ ]]; then
                value="${value:1:${#value}-2}"
            fi
            export "$key=$value"
        fi
    done < "$file"
}

load_env_file "$ENV_FILE"

ELASTIC_URL="${ELASTIC_URL:-http://localhost:9200}"
ELASTIC_PASSWORD="${ELASTIC_PASSWORD:-Elastic123!}"
LOGSTASH_TCP_HOST="${LOGSTASH_TCP_HOST:-localhost}"
LOGSTASH_TCP_PORT="${LOGSTASH_TCP_PORT:-5000}"
LOGSTASH_GELF_HOST="${LOGSTASH_GELF_HOST:-localhost}"
LOGSTASH_GELF_PORT="${LOGSTASH_GELF_PORT:-12201}"
TODAY_INDEX="application-logs-$(date +%Y.%m.%d)"

send_log_via_tcp() {
    local log_message="$1"
    if echo "$log_message" | nc -w 2 "$LOGSTASH_TCP_HOST" "$LOGSTASH_TCP_PORT" 2>/dev/null; then
        echo "✅ TCP: log enviado"
    else
        echo "❌ TCP: falha ao enviar (nc disponível? Logstash na porta $LOGSTASH_TCP_PORT?)"
        return 1
    fi
}

send_gelf_via_udp() {
    local payload="$1"
    if echo "$payload" | nc -u -w 2 "$LOGSTASH_GELF_HOST" "$LOGSTASH_GELF_PORT" 2>/dev/null; then
        echo "✅ GELF/UDP: log enviado"
    else
        echo "❌ GELF/UDP: falha (nc disponível? porta $LOGSTASH_GELF_PORT?)"
        return 1
    fi
}

check_services() {
    echo "🔍 Verificando serviços..."
    local ok=true

    if curl -sf -u "elastic:${ELASTIC_PASSWORD}" "${ELASTIC_URL}" > /dev/null; then
        echo "✅ Elasticsearch"
    else
        echo "❌ Elasticsearch não responde em ${ELASTIC_URL}"
        ok=false
    fi

    if nc -z "$LOGSTASH_TCP_HOST" "$LOGSTASH_TCP_PORT" 2>/dev/null; then
        echo "✅ Logstash TCP :${LOGSTASH_TCP_PORT}"
    else
        echo "⚠️  Logstash TCP :${LOGSTASH_TCP_PORT} indisponível"
    fi

    if nc -z -u "$LOGSTASH_GELF_HOST" "$LOGSTASH_GELF_PORT" 2>/dev/null; then
        echo "✅ Logstash GELF UDP :${LOGSTASH_GELF_PORT}"
    else
        echo "⚠️  Logstash GELF UDP :${LOGSTASH_GELF_PORT} (nc -u pode não detectar; tentativa de envio ainda será feita)"
    fi

    if curl -sf "http://localhost:5601/api/status" > /dev/null; then
        echo "✅ Kibana"
    else
        echo "⚠️  Kibana ainda não responde (pode estar inicializando)"
    fi

    $ok
}

generate_spring_log() {
    local levels=("INFO" "WARN" "ERROR" "DEBUG")
    local services=("auth-service" "user-service" "order-service" "payment-service")
    local level=${levels[$RANDOM % ${#levels[@]}]}
    local service=${services[$RANDOM % ${#services[@]}]}
    local ts
    ts=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")

    echo "{\"@timestamp\":\"${ts}\",\"timestamp\":\"${ts}\",\"level\":\"${level}\",\"message\":\"Spring Boot test log #${RANDOM}\",\"service\":\"${service}\",\"host\":\"spring-host\",\"source\":\"spring-boot-test\"}"
}

generate_gelf_log() {
    local ts
    ts=$(date +%s)
    echo "{\"version\":\"1.1\",\"host\":\"wildfly-server\",\"short_message\":\"WildFly GELF test payment timeout\",\"full_message\":\"com.example.PaymentService gateway timeout\",\"timestamp\":${ts},\"level\":3,\"_level_name\":\"ERROR\",\"facility\":\"wildfly-app\"}"
}

wait_for_index_docs() {
    local min_docs="${1:-1}"
    local retries=12
    local count=0

    while [ $retries -gt 0 ]; do
        count=$(curl -sf -u "elastic:${ELASTIC_PASSWORD}" \
            "${ELASTIC_URL}/${TODAY_INDEX}/_count" 2>/dev/null | grep -o '"count":[0-9]*' | cut -d: -f2)
        count=${count:-0}
        if [ "$count" -ge "$min_docs" ]; then
            echo "✅ Índice ${TODAY_INDEX}: ${count} documento(s)"
            return 0
        fi
        echo "⏳ Aguardando indexação (${count} docs)..."
        sleep 5
        retries=$((retries - 1))
    done
    echo "⚠️  Poucos documentos no índice ${TODAY_INDEX} — verifique Logstash"
    return 1
}

main() {
    echo "🚀 Teste end-to-end — Spring Boot + WildFly GELF"
    echo "   Índice alvo: ${TODAY_INDEX}"
    echo "=========================================="

    if ! check_services; then
        echo "❌ Suba o stack: docker compose up -d"
        exit 1
    fi

    echo ""
    echo "📤 1/2 — Simulando Spring Boot (TCP JSON :${LOGSTASH_TCP_PORT})..."
    for _ in {1..3}; do
        send_log_via_tcp "$(generate_spring_log)" || true
        sleep 0.3
    done

    echo ""
    echo "📤 2/2 — Simulando WildFly GELF (UDP :${LOGSTASH_GELF_PORT})..."
    for _ in {1..2}; do
        send_gelf_via_udp "$(generate_gelf_log)" || true
        sleep 0.3
    done

    echo ""
    echo "📋 Filebeat (WildFly server.log) envia automaticamente se o serviço filebeat estiver no compose."

    echo ""
    echo "🔎 Verificando indexação..."
    wait_for_index_docs 3 || true

    echo ""
    echo "=========================================="
    echo "🎯 Teste concluído!"
    echo ""
    echo "📊 Kibana:  http://localhost:5601"
    echo "   Login:   elastic / ${ELASTIC_PASSWORD}"
    echo "   Menu:    Dashboard → Logs de Aplicação - Overview"
    echo "   Discover: data view 'Logs de Aplicação'"
    echo ""
    echo "💡 Consulta rápida:"
    echo "   curl -u elastic:${ELASTIC_PASSWORD} \"${ELASTIC_URL}/${TODAY_INDEX}/_search?pretty&size=5\""
}

main
