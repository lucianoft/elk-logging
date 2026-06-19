# Carrega variaveis do .env (mesmo diretorio do script)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$EnvFile = Join-Path $ScriptDir ".env"

if (Test-Path $EnvFile) {
    Get-Content $EnvFile | ForEach-Object {
        $line = $_.Trim()
        if ($line -and -not $line.StartsWith('#') -and $line -match '^([^=]+)=(.*)$') {
            $name = $matches[1].Trim()
            $value = $matches[2].Trim()
            if ($value.StartsWith('"') -and $value.EndsWith('"')) {
                $value = $value.Substring(1, $value.Length - 2)
            }
            Set-Item -Path "env:$name" -Value $value
        }
    }
}

$ElasticUrl = if ($env:ELASTIC_URL) { $env:ELASTIC_URL } else { "http://localhost:9200" }
$ElasticPassword = if ($env:ELASTIC_PASSWORD) { $env:ELASTIC_PASSWORD } else { "Elastic123!" }
$LogstashHost = if ($env:LOGSTASH_TCP_HOST) { $env:LOGSTASH_TCP_HOST } else { "localhost" }
$LogstashPort = if ($env:LOGSTASH_PORT) { [int]$env:LOGSTASH_PORT } else { 5000 }
$GelfPort = if ($env:LOGSTASH_GELF_PORT) { [int]$env:LOGSTASH_GELF_PORT } else { 12201 }
$TodayIndex = "application-logs-$(Get-Date -Format 'yyyy.MM.dd')"

function Send-TcpLog {
    param([string]$Json)
    try {
        $client = New-Object System.Net.Sockets.TcpClient($LogstashHost, $LogstashPort)
        $stream = $client.GetStream()
        $writer = New-Object System.IO.StreamWriter($stream)
        $writer.WriteLine($Json)
        $writer.Flush()
        $client.Close()
        Write-Host "OK TCP: log enviado" -ForegroundColor Green
    }
    catch {
        Write-Host "Falha TCP: $_" -ForegroundColor Red
    }
}

function Send-UdpGelf {
    param([string]$Json)
    try {
        $udp = New-Object System.Net.Sockets.UdpClient
        $bytes = [Text.Encoding]::UTF8.GetBytes($Json)
        $udp.Send($bytes, $bytes.Length, $LogstashHost, $GelfPort) | Out-Null
        $udp.Close()
        Write-Host "OK GELF/UDP: log enviado" -ForegroundColor Green
    }
    catch {
        Write-Host "Falha GELF/UDP: $_" -ForegroundColor Red
    }
}

Write-Host "Teste end-to-end - indice: $TodayIndex"
Write-Host "=========================================="

$levels = @("INFO", "WARN", "ERROR")
$services = @("auth-service", "order-service", "payment-service")

Write-Host ""
Write-Host "1/2 Spring Boot (TCP)..."
foreach ($i in 1..3) {
    $ts = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
    $level = $levels | Get-Random
    $service = $services | Get-Random
    $payload = @{
        "@timestamp" = $ts
        "timestamp"  = $ts
        "level"      = $level
        "message"    = "Spring Boot test $i"
        "service"    = $service
        "source"     = "spring-boot-test"
    }
    $json = $payload | ConvertTo-Json -Compress
    Send-TcpLog -Json $json
    Start-Sleep -Milliseconds 300
}

Write-Host ""
Write-Host "2/2 WildFly GELF (UDP)..."
foreach ($i in 1..2) {
    $ts = [int][double]::Parse((Get-Date -UFormat %s))
    $payload = @{
        "version"       = "1.1"
        "host"          = "wildfly-server"
        "short_message" = "GELF test $i"
        "timestamp"     = $ts
        "level"         = 3
        "_level_name"   = "ERROR"
        "facility"      = "wildfly-app"
    }
    $json = $payload | ConvertTo-Json -Compress
    Send-UdpGelf -Json $json
    Start-Sleep -Milliseconds 300
}

Write-Host ""
Write-Host "Filebeat envia server.log automaticamente via docker compose."

$cred = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("elastic:$ElasticPassword"))
Start-Sleep -Seconds 8
try {
    $count = Invoke-RestMethod -Uri "$ElasticUrl/$TodayIndex/_count" -Headers @{ Authorization = "Basic $cred" }
    Write-Host ""
    Write-Host "Indice ${TodayIndex}: $($count.count) documento(s)" -ForegroundColor Cyan
}
catch {
    Write-Host ""
    Write-Host "Aguardando indexacao - verifique Logstash se count=0" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Kibana: http://localhost:5601"
Write-Host "Login: elastic / $ElasticPassword"
Write-Host "Dashboard: Logs de Aplicacao - Overview"
