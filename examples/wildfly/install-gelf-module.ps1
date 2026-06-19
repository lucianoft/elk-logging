# Instala módulo logstash-gelf no WildFly 21+ (Windows)
param(
    [string]$WildFlyHome = $env:WILDFLY_HOME,
    [string]$GelfVersion = "1.15.1"
)

if (-not $WildFlyHome) {
    Write-Error "Defina WILDFLY_HOME ou passe -WildFlyHome C:\caminho\wildfly-21"
    exit 1
}

$ModuleDir = Join-Path $WildFlyHome "modules\system\layers\base\biz\paluch\logging\main"
$ZipUrl = "https://repo1.maven.org/maven2/biz/paluch/logging/logstash-gelf/$GelfVersion/logstash-gelf-$GelfVersion-logging-module.zip"
$BaseDir = Join-Path $WildFlyHome "modules\system\layers\base"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$TempZip = Join-Path $env:TEMP "logstash-gelf-logging-module.zip"

Write-Host "=== Instalando logstash-gelf $GelfVersion ==="
New-Item -ItemType Directory -Force -Path $ModuleDir | Out-Null

Invoke-WebRequest -Uri $ZipUrl -OutFile $TempZip -UseBasicParsing
Expand-Archive -Path $TempZip -DestinationPath $BaseDir -Force
Remove-Item $TempZip -Force

Write-Host "Modulo instalado em: $ModuleDir"
Get-ChildItem $ModuleDir

Write-Host ""
Write-Host "Proximo passo:"
Write-Host "  1. Copie standalone-logging-gelf.xml para standalone.xml (subsystem logging), ou"
Write-Host "  2. bin\jboss-cli.bat --connect --file=$ScriptDir\configure-gelf.cli"
