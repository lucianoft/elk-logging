# Integração WildFly → ELK

Este guia cobre as **duas formas** suportadas pelo stack para enviar logs do WildFly ao Kibana.

## Opção A — Filebeat (recomendado para `server.log`)

Ideal quando você quer usar o log padrão do WildFly (`standalone/log/server.log`) sem alterar o `standalone.xml`.

### 1. Instalar Filebeat no servidor WildFly

Baixe em: https://www.elastic.co/downloads/beats/filebeat (versão **8.13.x** compatível com o stack).

### 2. Configurar

Copie `examples/filebeat/filebeat.yml` e ajuste:

```yaml
filebeat.inputs:
  - type: log
    paths:
      - /opt/wildfly/standalone/log/server.log   # seu path real
    fields:
      service: minha-app-wildfly
      environment: production

output.logstash:
  hosts: ["IP_DO_LOGSTASH:5044"]
```

### 3. Iniciar

```bash
sudo filebeat setup   # opcional
sudo systemctl enable filebeat
sudo systemctl start filebeat
```

### 4. Validar no Kibana

- **Discover** → data view **Logs de Aplicação**
- Filtro: `source: wildfly-filebeat`
- Ou painel **WildFly** no dashboard **Logs de Aplicação - Overview**

### Demo local (Docker)

O `docker-compose.yaml` inclui um serviço **filebeat** que lê `examples/wildfly/sample-logs/server.log` e envia para o Logstash — útil para testar sem servidor WildFly real.

---

## Opção B — GELF handler (JSON via UDP) — recomendado

Envia logs em tempo real via UDP para a porta **12201** do Logstash. **Não precisa de Filebeat.**

### Arquivos deste repositório

| Arquivo | Uso |
|---------|-----|
| `standalone-logging-gelf.xml` | Subsystem `<logging>` completo para WildFly 21 |
| `configure-gelf.cli` | Aplicar via CLI sem editar XML |
| `install-gelf-module.ps1` | Instalar módulo GELF no Windows |
| `install-gelf-module.sh` | Instalar módulo GELF no Linux |
| `gelf-handler.xml` | Fragmento mínimo (só o handler) |

### Passo a passo — WildFly 21 (Windows + Logstash Docker)

**1. Instalar módulo GELF**

```powershell
$env:WILDFLY_HOME = "C:\wildfly-21.0.1.Final"
cd C:\development\java\elk-logging-main\elk-logging-main\examples\wildfly
.\install-gelf-module.ps1
```

**2. Configurar logging** — escolha **uma** opção:

**Opção A — editar `standalone.xml`**

Abra `%WILDFLY_HOME%\standalone\configuration\standalone.xml`, localize:

```xml
<subsystem xmlns="urn:jboss:domain:logging:8.0">
```

Substitua **todo** esse bloco (até `</subsystem>`) pelo conteúdo de `standalone-logging-gelf.xml` (sem os comentários do topo).

Ajuste se necessário:

- `udp:localhost` → IP do servidor ELK (se WildFly estiver em outra máquina)
- `com.suaempresa` → pacote Java da sua aplicação

**Opção B — via CLI (WildFly já rodando)**

```cmd
%WILDFLY_HOME%\bin\jboss-cli.bat --connect --file=configure-gelf.cli
```

**3. Reiniciar WildFly** (se editou o XML manualmente)

```cmd
%WILDFLY_HOME%\bin\standalone.bat
```

**4. Validar no Kibana**

- Filtro: `source: wildfly-gelf`
- Ou: `facility: wildfly-app`
- Teste sem WildFly: `./send-test-logs.sh`

---

## Formato esperado no Kibana

| Campo | Origem Filebeat | Origem GELF |
|-------|-----------------|-------------|
| `@timestamp` | parse do log / ingest | timestamp GELF |
| `level` | grok | `_level_name` |
| `message` | grok | `short_message` |
| `logger` | grok `[classe]` | — |
| `thread` | grok `(thread)` | — |
| `service` | fields.service | `facility` |
| `source` | wildfly-filebeat | wildfly-gelf |

---

## Troubleshooting

| Problema | Solução |
|----------|---------|
| Logs não aparecem | `docker compose logs logstash` — erros de pipeline? |
| Filebeat não conecta | Firewall porta **5044** aberta até o Logstash |
| GELF não chega | Firewall UDP **12201**; confirme `host=udp:...` |
| Grok falhou (`_grokparsefailure`) | Formato do `server.log` diferente — ajuste `logstash/patterns/wildfly` |
| Kibana vazio | Aguarde ~30s; confirme índice `application-logs-YYYY.MM.dd` |

```bash
curl -u elastic:SENHA http://localhost:9200/_cat/indices?v
curl -u elastic:SENHA "http://localhost:9200/application-logs-$(date +%Y.%m.%d)/_search?pretty&size=3"
```
