#!/bin/bash
# Instala módulo logstash-gelf no WildFly 21+
set -e

GELF_VERSION="${GELF_VERSION:-1.15.1}"
WILDFLY_HOME="${WILDFLY_HOME:?Defina WILDFLY_HOME (ex: export WILDFLY_HOME=/opt/wildfly)}"

MODULE_DIR="${WILDFLY_HOME}/modules/system/layers/base/biz/paluch/logging/main"
JAR_NAME="logstash-gelf-${GELF_VERSION}.jar"
JAR_URL="https://repo1.maven.org/maven2/biz/paluch/logging/logstash-gelf/${GELF_VERSION}/${JAR_NAME}"
ZIP_URL="https://repo1.maven.org/maven2/biz/paluch/logging/logstash-gelf/${GELF_VERSION}/logstash-gelf-${GELF_VERSION}-logging-module.zip"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Instalando logstash-gelf ${GELF_VERSION} em ${MODULE_DIR} ==="
mkdir -p "${MODULE_DIR}"

if command -v curl >/dev/null 2>&1; then
    echo "Baixando pacote logging-module..."
    TMP_ZIP="$(mktemp)"
    curl -fsSL "${ZIP_URL}" -o "${TMP_ZIP}"
    unzip -qo "${TMP_ZIP}" -d "${WILDFLY_HOME}/modules/system/layers/base/"
    rm -f "${TMP_ZIP}"
elif command -v wget >/dev/null 2>&1; then
    TMP_ZIP="$(mktemp)"
    wget -q "${ZIP_URL}" -O "${TMP_ZIP}"
    unzip -qo "${TMP_ZIP}" -d "${WILDFLY_HOME}/modules/system/layers/base/"
    rm -f "${TMP_ZIP}"
else
    echo "Baixando JAR..."
    curl -fsSL "${JAR_URL}" -o "${MODULE_DIR}/${JAR_NAME}" 2>/dev/null || wget -q "${JAR_URL}" -O "${MODULE_DIR}/${JAR_NAME}"
    cp "${SCRIPT_DIR}/module/module.xml" "${MODULE_DIR}/module.xml"
fi

echo "✅ Módulo instalado:"
ls -la "${MODULE_DIR}"
echo ""
echo "Próximo passo:"
echo "  - Edite standalone.xml (standalone-logging-gelf.xml), ou"
echo "  - bin/jboss-cli.sh --connect --file=${SCRIPT_DIR}/configure-gelf.cli"
