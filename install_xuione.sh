#!/bin/bash
# ==============================================================================
# ⚡ Instalador Automático XUI One 1.5.12 (GitHub Release)
# ==============================================================================

clear
echo "=========================================================="
echo " ⚡ INICIANDO INSTALAÇÃO AUTOMÁTICA XUI ONE 1.5.12        "
echo "=========================================================="
sleep 2

URL_XUI="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui.tar.gz"
URL_CRACK="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui_crack.tar.gz"
URL_LIBSSL="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/libssl1.1_1.1.1f-1ubuntu2_amd64.deb"
URL_DB="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/database.sql"

export DEBIAN_FRONTEND=noninteractive

echo "[1/6] Atualizando sistema e instalando dependências..."
apt-get update -y
apt-get install -y wget curl unzip tar python3 python3-pip python3-dev net-tools libxslt1.1 libcurl4 libgeoip1 ufw software-properties-common

echo "[2/6] Instalando libssl1.1 (compatibilidade Ubuntu 22.04/24.04)..."
if [ -n "$URL_LIBSSL" ]; then
    wget -q "$URL_LIBSSL" -O /tmp/libssl1.1.deb
    if [ -s "/tmp/libssl1.1.deb" ]; then
        dpkg -i /tmp/libssl1.1.deb || apt-get install -f -y
    fi
    rm -f /tmp/libssl1.1.deb
fi

echo "[3/6] Baixando e extraindo pacote principal XUI One..."
rm -rf /tmp/xui_install
mkdir -p /tmp/xui_install
wget -q "$URL_XUI" -O /tmp/xui.tar.gz
if [ ! -s "/tmp/xui.tar.gz" ]; then
    echo "❌ Falha ao baixar xui.tar.gz. Verifique a URL da Release no GitHub."
    exit 1
fi
tar -xzf /tmp/xui.tar.gz -C /tmp/xui_install
rm -f /tmp/xui.tar.gz

echo "[4/6] Executando instalador base do XUI One..."
cd /tmp/xui_install
if [ -f "install" ]; then
    chmod +x install
    ./install
elif [ -f "install.python3" ]; then
    python3 install.python3
else
    SUB_INSTALL=$(find /tmp/xui_install -maxdepth 2 -name "install" | head -n 1)
    if [ -n "$SUB_INSTALL" ]; then
        cd "$(dirname "$SUB_INSTALL")"
        chmod +x install
        ./install
    fi
fi

echo "[5/6] Aplicando ativação / crack (xui.so + license)..."
if [ -n "$URL_CRACK" ]; then
    rm -rf /tmp/xui_crack
    mkdir -p /tmp/xui_crack
    wget -q "$URL_CRACK" -O /tmp/xui_crack.tar.gz
    if [ -s "/tmp/xui_crack.tar.gz" ]; then
        tar -xzf /tmp/xui_crack.tar.gz -C /tmp/xui_crack
        XUI_SO=$(find /tmp/xui_crack -name "xui.so" | head -n 1)
        XUI_LIC=$(find /tmp/xui_crack -name "license" | head -n 1)
        EXT_DIR=$(find /home/xui/bin/php/lib/php/extensions -maxdepth 1 -type d -name "no-debug-*" 2>/dev/null | head -n 1)
        if [ -n "$XUI_SO" ] && [ -n "$EXT_DIR" ]; then
            cp -f "$XUI_SO" "$EXT_DIR/xui.so"
        fi
        if [ -n "$XUI_LIC" ]; then
            mkdir -p /home/xui/config
            cp -f "$XUI_LIC" /home/xui/config/license
        fi
        if [ -f "/tmp/xui_crack/install.python3" ]; then
            cd /tmp/xui_crack && python3 install.python3 || true
        fi
    fi
    rm -rf /tmp/xui_crack /tmp/xui_crack.tar.gz
fi

echo "[6/6] Verificando banco de dados e reiniciando serviços..."
if [ -n "$URL_DB" ]; then
    echo "📥 Baixando e importando database.sql (pode levar alguns minutos)..."
    wget -q "$URL_DB" -O /tmp/xui_db_download
    if [ -s "/tmp/xui_db_download" ]; then
        if file /tmp/xui_db_download | grep -qi "Zip archive"; then
            mkdir -p /tmp/xui_db_ext
            unzip -oq /tmp/xui_db_download -d /tmp/xui_db_ext
            SQL_FILE=$(find /tmp/xui_db_ext -name "*.sql" | head -n 1)
            [ -n "$SQL_FILE" ] && mysql xui < "$SQL_FILE"
            rm -rf /tmp/xui_db_ext
        else
            mysql xui < /tmp/xui_db_download
        fi
    fi
    rm -f /tmp/xui_db_download
fi

chown -R xui:xui /home/xui 2>/dev/null || true
/home/xui/service restart 2>/dev/null || true
rm -rf /tmp/xui_install

echo "=========================================================="
echo " ✅ INSTALAÇÃO DO XUI ONE CONCLUÍDA!                      "
echo "=========================================================="