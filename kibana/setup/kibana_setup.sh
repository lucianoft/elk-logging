#!/bin/bash
set -e

WAIT_TIME=${WAIT_TIME:-60}
MAX_RETRIES=${MAX_RETRIES:-30}
KIBANA_URL=http://localhost:5601
ELASTIC_URL="${ELASTICSEARCH_HOSTS:-http://elasticsearch:9200}"
ELASTIC_PASSWORD="${ELASTIC_PASSWORD:-Elastic123!}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

log "🚀 Configuração do Kibana (data views, buscas salvas, dashboard)..."

retry_command() {
    local cmd="$1"
    local description="$2"
    local retry_count=0
    while [ $retry_count -lt $MAX_RETRIES ]; do
        if eval "$cmd"; then
            log "✅ $description"
            return 0
        fi
        retry_count=$((retry_count + 1))
        log "⚠️  $description (tentativa $retry_count/$MAX_RETRIES)"
        sleep 10
    done
    log "❌ Falha: $description"
    return 1
}

kibana_request() {
    local method=$1
    local path=$2
    local data=$3
    local full_url="${KIBANA_URL}${path}"
    local retry_count=0

    while [ $retry_count -lt $MAX_RETRIES ]; do
        local response
        response=$(curl -s -u "elastic:${ELASTIC_PASSWORD}" \
            -X "$method" \
            -H "Content-Type: application/json" \
            -H "kbn-xsrf: true" \
            ${data:+--data "$data"} \
            -w "\n%{http_code}" \
            "$full_url" 2>/dev/null)

        local http_code
        http_code=$(echo "$response" | tail -1)
        local body
        body=$(echo "$response" | sed '$d')

        if [ "$http_code" -eq 200 ] || [ "$http_code" -eq 201 ] || [ "$http_code" -eq 409 ]; then
            echo "$body"
            return 0
        fi
        retry_count=$((retry_count + 1))
        log "⚠️  HTTP $http_code em $method $path (tentativa $retry_count/$MAX_RETRIES)"
        sleep 5
    done
    return 1
}

get_data_view_id() {
    local response
    response=$(curl -s -u "elastic:${ELASTIC_PASSWORD}" \
        "${KIBANA_URL}/api/data_views/find?search=application-logs" \
        -H "kbn-xsrf: true")
    echo "$response" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4
}

retry_command "curl -s -u elastic:${ELASTIC_PASSWORD} '${ELASTIC_URL}' > /dev/null" "Elasticsearch pronto"
retry_command "curl -s -u elastic:${ELASTIC_PASSWORD} '${KIBANA_URL}/api/status' > /dev/null" "Kibana pronto"

log "📊 Criando data view application-logs-*..."
DATA_VIEW_RESPONSE=$(kibana_request "POST" "/api/data_views/data_view" '{
  "data_view": {
    "title": "application-logs-*",
    "name": "Logs de Aplicação",
    "timeFieldName": "@timestamp",
    "allowNoIndex": true
  },
  "override": true
}' 2>/dev/null || true)

DATA_VIEW_ID=$(echo "$DATA_VIEW_RESPONSE" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)

if [ -z "$DATA_VIEW_ID" ]; then
    sleep 5
    DATA_VIEW_ID=$(get_data_view_id)
fi

if [ -z "$DATA_VIEW_ID" ]; then
    log "⚠️  Data view ainda indisponível (índices podem não existir). Continuando..."
    DATA_VIEW_ID="application-logs-star"
fi
log "✅ Data view ID: $DATA_VIEW_ID"

create_saved_search() {
    local id="$1"
    local title="$2"
    local query="$3"

    kibana_request "POST" "/api/saved_objects/search/${id}?overwrite=true" "{
      \"attributes\": {
        \"title\": \"${title}\",
        \"description\": \"\",
        \"columns\": [\"@timestamp\", \"level\", \"source\", \"service\", \"message\"],
        \"sort\": [[\"@timestamp\", \"desc\"]],
        \"kibanaSavedObjectMeta\": {
          \"searchSourceJSON\": \"{\\\"query\\\":{\\\"language\\\":\\\"kuery\\\",\\\"query\\\":\\\"${query}\\\"},\\\"filter\\\":[],\\\"indexRefName\\\":\\\"kibanaSavedObjectMeta.searchSourceJSON.index\\\"}\"
        }
      },
      \"references\": [{
        \"name\": \"kibanaSavedObjectMeta.searchSourceJSON.index\",
        \"type\": \"index-pattern\",
        \"id\": \"${DATA_VIEW_ID}\"
      }]
    }" > /dev/null && log "✅ Saved search: ${title}" || log "⚠️  Saved search: ${title}"
}

log "🔍 Criando buscas salvas..."
create_saved_search "search-all-logs" "Todos os Logs" ""
create_saved_search "search-spring-boot" "Spring Boot" "source:(spring-boot OR application-tcp OR spring-boot-test)"
create_saved_search "search-wildfly" "WildFly" "source:(wildfly-filebeat OR wildfly-gelf OR wildfly-demo)"
create_saved_search "search-errors" "Erros e Fatais" "level:(ERROR OR FATAL)"

log "📈 Criando dashboard..."
kibana_request "POST" "/api/saved_objects/dashboard/dashboard-app-logs?overwrite=true" "{
  \"attributes\": {
    \"title\": \"Logs de Aplicação - Overview\",
    \"description\": \"Spring Boot e WildFly\",
    \"panelsJSON\": \"[{\\\"version\\\":\\\"8.13.4\\\",\\\"type\\\":\\\"search\\\",\\\"gridData\\\":{\\\"x\\\":0,\\\"y\\\":0,\\\"w\\\":24,\\\"h\\\":15,\\\"i\\\":\\\"1\\\"},\\\"panelIndex\\\":\\\"1\\\",\\\"embeddableConfig\\\":{\\\"title\\\":\\\"Spring Boot\\\"},\\\"panelRefName\\\":\\\"panel_spring\\\"},{\\\"version\\\":\\\"8.13.4\\\",\\\"type\\\":\\\"search\\\",\\\"gridData\\\":{\\\"x\\\":24,\\\"y\\\":0,\\\"w\\\":24,\\\"h\\\":15,\\\"i\\\":\\\"2\\\"},\\\"panelIndex\\\":\\\"2\\\",\\\"embeddableConfig\\\":{\\\"title\\\":\\\"WildFly\\\"},\\\"panelRefName\\\":\\\"panel_wildfly\\\"},{\\\"version\\\":\\\"8.13.4\\\",\\\"type\\\":\\\"search\\\",\\\"gridData\\\":{\\\"x\\\":0,\\\"y\\\":15,\\\"w\\\":48,\\\"h\\\":15,\\\"i\\\":\\\"3\\\"},\\\"panelIndex\\\":\\\"3\\\",\\\"embeddableConfig\\\":{\\\"title\\\":\\\"Erros\\\"},\\\"panelRefName\\\":\\\"panel_errors\\\"}]\",
    \"optionsJSON\": \"{\\\"useMargins\\\":true,\\\"syncColors\\\":false,\\\"hidePanelTitles\\\":false}\",
    \"version\": 1,
    \"timeRestore\": true,
    \"kibanaSavedObjectMeta\": {
      \"searchSourceJSON\": \"{\\\"query\\\":{\\\"query\\\":\\\"\\\",\\\"language\\\":\\\"kuery\\\"},\\\"filter\\\":[]}\"
    }
  },
  \"references\": [
    {\"name\": \"panel_spring\", \"type\": \"search\", \"id\": \"search-spring-boot\"},
    {\"name\": \"panel_wildfly\", \"type\": \"search\", \"id\": \"search-wildfly\"},
    {\"name\": \"panel_errors\", \"type\": \"search\", \"id\": \"search-errors\"}
  ]
}" > /dev/null && log "✅ Dashboard criado" || log "⚠️  Dashboard (pode já existir)"

kibana_request "POST" "/api/kibana/settings" '{
  "changes": {
    "dateFormat:tz": "America/Sao_Paulo"
  }
}' > /dev/null || true

echo ""
echo "=========================================================="
echo "🎉 Kibana configurado!"
echo "🌐 http://localhost:5601"
echo "👤 elastic / ${ELASTIC_PASSWORD}"
echo "📊 Dashboard: Logs de Aplicação - Overview"
echo "=========================================================="

exit 0
