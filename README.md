# elk-logging

Stack ELK completa para centralizar e visualizar logs de **Spring Boot** e **WildFly** no Kibana.

## O que está incluído

| Componente | Função |
|------------|--------|
| **Elasticsearch** | Armazena logs no índice `application-logs-*` |
| **Logstash** | Recebe Spring Boot (TCP), WildFly GELF (UDP), Filebeat (5044) |
| **Kibana** | Data view, buscas salvas e **dashboard** prontos |
| **Filebeat** | Demo WildFly — lê `server.log` de exemplo e envia ao Logstash |
| **ILM** | Retenção automática (padrão **30 dias**) |

## Início rápido

```bash
cd elk-logging-main
docker compose up -d
```

Aguarde ~3–5 min (primeira subida). Verifique:

```bash
docker compose ps
```

### Testar envio de logs

**Linux / Git Bash:**

```bash
./send-test-logs.sh
```

**Windows (PowerShell):**

```powershell
.\send-test-logs.ps1
```

### Ver no Kibana

1. Abra http://localhost:5601
2. Login: `elastic` / `Elastic123!` (ou senha do `.env`)
3. Menu **Dashboard** → **Logs de Aplicação - Overview**
4. Ou **Discover** → data view **Logs de Aplicação**

## Portas

| Porta | Uso |
|-------|-----|
| 5601 | Kibana |
| 9200 | Elasticsearch |
| 5000 | Spring Boot — JSON TCP/UDP |
| 5044 | Filebeat |
| 12201 | WildFly GELF — UDP |

## Spring Boot

1. Dependência Maven → `examples/spring-boot/pom-dependencies.xml`
2. `logback-spring.xml` → `src/main/resources/`
3. `application.properties`:

```properties
logging.logstash.host=IP_DO_SERVIDOR_ELK
logging.logstash.port=5000
```

Logs aparecem com `source: spring-boot` no Kibana.

## WildFly

| Método | Documentação |
|--------|--------------|
| **Filebeat** (server.log) | `examples/filebeat/filebeat.yml` |
| **GELF** (UDP JSON) | `examples/wildfly/README.md` |

Demo local: o serviço **filebeat** no compose envia `examples/wildfly/sample-logs/server.log` automaticamente.

## Configuração (.env)

```env
ELASTIC_PASSWORD=Elastic123!
KIBANA_SYSTEM_PASSWORD=Kibana123!
LOGSTASH_SYSTEM_PASSWORD=Logstash123!
ILM_RETENTION_DAYS=30
```

## Estrutura

```
├── docker-compose.yaml      # ES + Logstash + Kibana + Filebeat
├── logstash/pipeline/       # Pipeline unificado
├── elasticsearch/scripts/   # Usuários, roles, ILM
├── kibana/setup/            # Data views, dashboard
├── filebeat/                # Config do Filebeat (demo)
├── examples/
│   ├── spring-boot/
│   ├── wildfly/
│   └── filebeat/
├── send-test-logs.sh        # Teste Linux
└── send-test-logs.ps1       # Teste Windows
```

## Dashboard e filtros

Criados automaticamente no primeiro start do Kibana:

| Objeto | Descrição |
|--------|-----------|
| **Logs de Aplicação - Overview** | Dashboard com painéis Spring Boot, WildFly e Erros |
| **Spring Boot** | `source:(spring-boot OR application-tcp OR spring-boot-test)` |
| **WildFly** | `source:(wildfly-filebeat OR wildfly-gelf OR wildfly-demo)` |
| **Erros e Fatais** | `level:(ERROR OR FATAL)` |

## Produção

- Altere **todas** as senhas no `.env`
- Ajuste `ILM_RETENTION_DAYS` conforme política da empresa
- Ajuste `ES_JAVA_OPTS` / `LS_JAVA_OPTS` para carga real
- Restrinja portas 5000/5044/12201 à rede das aplicações
- Use TLS/reverse proxy se exposto externamente

## Troubleshooting

Se logs não indexarem (403 no Logstash), faça reset limpo:

```bash
./validate-stack.sh
```

```bash
# Logs dos serviços
docker compose logs elasticsearch logstash kibana filebeat

# Índices
curl -u elastic:Elastic123! http://localhost:9200/_cat/indices?v

# Documentos de hoje
curl -u elastic:Elastic123! "http://localhost:9200/application-logs-$(date +%Y.%m.%d)/_search?pretty&size=5"
```

Se o Kibana não mostrar dashboard após upgrade de volume antigo:

```bash
docker compose exec kibana rm -f /tmp/setup-completed
docker compose restart kibana
```
