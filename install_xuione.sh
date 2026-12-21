#!/bin/bash
# ==============================================================================
# ⚡ Instalador Definitivo XUI One 1.5.12 (Híbrido: Nativo 20.04 / Docker 22-26)
# ==============================================================================

set -e
clear
echo "=========================================================="
echo " ⚡ INICIANDO INSTALAÇÃO AUTOMÁTICA XUI ONE 1.5.12        "
echo "=========================================================="

ARCH=$(uname -m)
OS=$(grep -w ID /etc/os-release | cut -d= -f2 | tr -d '"')
VER=$(grep -w VERSION_ID /etc/os-release | cut -d= -f2 | tr -d '"')
echo "Sistema detectado: $OS $VER ($ARCH)"

if [ "$ARCH" != "x86_64" ]; then
    echo "❌ ERRO: Esta VPS usa arquitetura $ARCH (ARM). O XUI One requer x86_64 (amd64)."
    exit 1
fi

export URL_XUI="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui.tar.gz"
export URL_CRACK="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui_crack.tar.gz"
export URL_LIBSSL="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/libssl1.1_1.1.1f-1ubuntu2_amd64.deb"
export URL_DB=""
export DEBIAN_FRONTEND=noninteractive

# ==============================================================================
# GERA O SCRIPT INTERNO DE INSTALAÇÃO NATIVA (UBUNTU 20.04)
# ==============================================================================
cat << 'INNER_SCRIPT' > /tmp/xui_inner_install.sh
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive

IS_DOCKER=0
[ -f /.dockerenv ] && IS_DOCKER=1

echo "[1/7] Instalando dependências do Ubuntu 20.04 (incluindo libs PHP-FPM e SSH2)..."
rm -f /var/lib/dpkg/lock-frontend /var/cache/apt/archives/lock /var/lib/dpkg/lock /var/lib/apt/lists/lock
if [ "$IS_DOCKER" -eq 0 ]; then
    systemctl stop apache2 2>/dev/null || true
    systemctl disable apache2 2>/dev/null || true
    apt-get remove --purge -y apache2 apache2-bin apache2-utils mysql-server >/dev/null 2>&1 || true
fi

apt-get update -y >/dev/null 2>&1
for pkg in \
    sudo procps psmisc cron tzdata ca-certificates file cpufrequtils iproute2 \
    python3 python3-dev python-is-python3 net-tools dirmngr gpg-agent \
    software-properties-common libmaxminddb0 libmaxminddb-dev mmdb-bin \
    libcurl4 libxslt1-dev libonig-dev libonig5 e2fsprogs wget curl mariadb-server \
    sysstat alsa-utils v4l-utils certbot libjpeg-dev libjpeg8 libpng-dev libpng16-16 \
    libfreetype6 libzip5 libwebp6 libxpm4 libxml2 libicu66 libssl1.1 libssh2-1 \
    xz-utils zip unzip iptables libmcrypt4; do
    apt-get install -yq "$pkg" >/dev/null 2>&1 || true
done

echo "[2/7] Criando usuário xui e baixando xui.tar.gz..."
if ! id -u xui >/dev/null 2>&1; then
    adduser --system --shell /bin/false --group --disabled-login xui >/dev/null 2>&1
fi
mkdir -p /home/xui /etc/mysql

wget -q "$URL_XUI" -O /tmp/xui.tar.gz
if [ ! -s "/tmp/xui.tar.gz" ]; then
    echo "❌ Falha ao baixar xui.tar.gz. Verifique a URL da Release no GitHub."
    exit 1
fi
tar -zxf /tmp/xui.tar.gz -C /home/xui/
rm -f /tmp/xui.tar.gz

if [ ! -f "/home/xui/status" ]; then
    echo "❌ Falha ao extrair /home/xui/status."
    exit 1
fi

NGINX_CONF="/home/xui/bin/nginx/conf/nginx.conf"
if [ -f "$NGINX_CONF" ]; then
    if grep -qE '^\s*user\s+' "$NGINX_CONF"; then
        sed -i -E 's/^\s*user\s+[^;]+;/user xui;/' "$NGINX_CONF"
    else
        sed -i '1i user xui;' "$NGINX_CONF"
    fi
fi

echo "[3/7] Configurando e iniciando MariaDB..."
if [ "$IS_DOCKER" -eq 0 ]; then
    systemctl stop mariadb 2>/dev/null || true
else
    service mysql stop 2>/dev/null || service mariadb stop 2>/dev/null || true
fi

id -u mysql >/dev/null 2>&1 || useradd -r -s /bin/false mysql
mkdir -p /var/lib/mysql /run/mysqld
chmod 755 /var /var/lib /var/lib/mysql /run/mysqld
chown -R mysql:mysql /var/lib/mysql /run/mysqld

if [ ! -d /var/lib/mysql/mysql ]; then
    INSTALL_DB=$(command -v mariadb-install-db || command -v mysql_install_db)
    "$INSTALL_DB" --no-defaults --user=mysql --basedir=/usr --datadir=/var/lib/mysql --skip-test-db >/dev/null 2>&1
    chown -R mysql:mysql /var/lib/mysql
fi

cat << 'MYCNF' > /etc/mysql/my.cnf
# XUI
[client]
port                    = 3306
socket                  = /run/mysqld/mysqld.sock

[mysqld]
user                    = mysql
port                    = 3306
socket                  = /run/mysqld/mysqld.sock
basedir                 = /usr
datadir                 = /var/lib/mysql
tmpdir                  = /tmp
bind-address            = 0.0.0.0
skip-external-locking
skip-name-resolve

key_buffer_size         = 128M
max_allowed_packet      = 64M
max_connections         = 1000
open_files_limit        = 16384
table_open_cache        = 2048
table_definition_cache  = 2048
tmp_table_size          = 256M
max_heap_table_size     = 256M

innodb_buffer_pool_size = 1G
innodb_flush_log_at_trx_commit = 2
innodb_file_per_table   = 1
innodb_lock_wait_timeout = 50
performance_schema      = 0

sql_mode                = "NO_ENGINE_SUBSTITUTION"

[mysqldump]
quick
quote-names
max_allowed_packet      = 64M
MYCNF

if [ "$IS_DOCKER" -eq 0 ]; then
    systemctl restart mariadb
    systemctl enable mariadb >/dev/null 2>&1 || true
else
    service mysql start >/dev/null 2>&1 || service mariadb start >/dev/null 2>&1
fi

echo "[4/7] Configurando banco xui, Redis e código Admin..."
python3 - << 'PY_FULL'
import os, random, socket, io

rChoice = "23456789abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ"
def gen(n=32):
    return ''.join(random.choice(rChoice) for _ in range(n))

def get_ip():
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except:
        return os.popen("curl -4 -s ifconfig.me").read().strip()

rUsername = gen(32)
rPassword = gen(32)

os.system('mysql -u root -e "DROP DATABASE IF EXISTS xui; CREATE DATABASE xui;"')
os.system('mysql -u root -e "DROP DATABASE IF EXISTS xui_migrate; CREATE DATABASE xui_migrate;"')
if os.path.exists("/home/xui/bin/install/database.sql"):
    os.system('mysql -u root xui < "/home/xui/bin/install/database.sql"')

for host in ["localhost", "127.0.0.1"]:
    os.system(f'mysql -u root -e "DROP USER IF EXISTS \'{rUsername}\'@\'{host}\'; CREATE USER \'{rUsername}\'@\'{host}\' IDENTIFIED BY \'{rPassword}\';"')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON xui.* TO \'{rUsername}\'@\'{host}\' WITH GRANT OPTION;"')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON xui_migrate.* TO \'{rUsername}\'@\'{host}\';"')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON mysql.* TO \'{rUsername}\'@\'{host}\';"')
os.system('mysql -u root -e "FLUSH PRIVILEGES;"')

os.makedirs("/home/xui/config", exist_ok=True)
with io.open("/home/xui/config/config.ini", "w", encoding="utf-8") as f:
    f.write(f'[XUI]\nhostname    =   "127.0.0.1"\ndatabase    =   "xui"\nport        =   3306\nserver_id   =   1\nlicense     =   "cracked"\n\n[Encrypted]\nusername    =   "{rUsername}"\npassword    =   "{rPassword}"\n')

os.makedirs("/home/xui/bin/redis", exist_ok=True)
if not os.path.exists("/home/xui/bin/redis/redis.conf"):
    with io.open("/home/xui/bin/redis/redis.conf", "w", encoding="utf-8") as f:
        f.write("bind 127.0.0.1\nprotected-mode yes\nport 6379\ndaemonize yes\npidfile /home/xui/bin/redis/redis-server.pid\nlogfile /home/xui/bin/redis/redis-server.log\ndir /home/xui/bin/redis/\n")

rCodeDir = "/home/xui/bin/nginx/conf/codes/"
os.makedirs(rCodeDir, exist_ok=True)
rHasAdmin = None
for fn in os.listdir(rCodeDir):
    if fn.endswith(".conf"):
        if fn == "setup.conf":
            os.remove(rCodeDir + fn)
        elif "/home/xui/admin" in open(rCodeDir + fn, "r").read():
            rHasAdmin = fn

if not rHasAdmin:
    rCode = gen(8)
    os.system(f'mysql -u root -e "USE xui; INSERT INTO access_codes(code, type, enabled, groups) VALUES(\'{rCode}\', 0, 1, \'[1]\');"')
    if os.path.exists(rCodeDir + "template"):
        tpl = open(rCodeDir + "template").read()
        tpl = tpl.replace("#WHITELIST#", "").replace("#TYPE#", "admin").replace("#CODE#", rCode).replace("#BURST#", "500")
        with io.open(f"{rCodeDir}{rCode}.conf", "w", encoding="utf-8") as f:
            f.write(tpl)
else:
    rCode = rHasAdmin.split(".")[0]

ip = get_ip()
with io.open("/root/credentials.txt", "w", encoding="utf-8") as f:
    f.write(f"Painel Admin: http://{ip}/{rCode}\n")
    f.write("Login Padrao: admin / admin\n")
    f.write(f"MySQL Username: {rUsername}\n")
    f.write(f"MySQL Password: {rPassword}\n")
PY_FULL

echo "[5/7] Importando banco opcional (se informado) e aplicando xui_crack..."
sanitize_and_import_sql() {
    local sql_file="$1"
    sed -i \
        -e '/enable the sandbox mode/d' \
        -e 's/utf8mb3_uca1400_ai_ci/utf8_general_ci/g' \
        -e 's/utf8mb4_uca1400_ai_ci/utf8mb4_general_ci/g' \
        -e 's/utf8mb4_0900_ai_ci/utf8mb4_general_ci/g' \
        -e 's/utf8mb3_general_ci/utf8_general_ci/g' \
        -e 's/utf8mb3_unicode_ci/utf8_unicode_ci/g' \
        -e 's/CHARSET=utf8mb3/CHARSET=utf8/g' \
        -e 's/CHARACTER SET utf8mb3/CHARACTER SET utf8/g' \
        "$sql_file"
    mysql -u root -e "DROP DATABASE IF EXISTS xui; CREATE DATABASE xui;"
    mysql -u root xui < "$sql_file"
}

if [ -n "$URL_DB" ]; then
    wget -q "$URL_DB" -O /tmp/xui_db_download
    if [ -s "/tmp/xui_db_download" ]; then
        if file /tmp/xui_db_download | grep -qi "Zip archive"; then
            mkdir -p /tmp/xui_db_ext
            unzip -oq /tmp/xui_db_download -d /tmp/xui_db_ext
            SQL_FILE=$(find /tmp/xui_db_ext -name "*.sql" | head -n 1)
            [ -n "$SQL_FILE" ] && sanitize_and_import_sql "$SQL_FILE"
            rm -rf /tmp/xui_db_ext
        else
            sanitize_and_import_sql /tmp/xui_db_download
        fi
    fi
    rm -f /tmp/xui_db_download
fi

if [ -n "$URL_CRACK" ]; then
    rm -rf /tmp/xui_crack
    mkdir -p /tmp/xui_crack
    wget -q "$URL_CRACK" -O /tmp/xui_crack.tar.gz
    if [ -s "/tmp/xui_crack.tar.gz" ]; then
        tar -xzf /tmp/xui_crack.tar.gz -C /tmp/xui_crack
        XUI_SO=$(find /tmp/xui_crack -name "xui.so" | head -n 1)
        XUI_LIC=$(find /tmp/xui_crack -name "license" | head -n 1)
        EXT_DIR=$(find /home/xui/bin/php/lib/php/extensions -maxdepth 1 -type d -name "no-debug-*" 2>/dev/null | head -n 1)
        [ -z "$EXT_DIR" ] && EXT_DIR="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902"
        mkdir -p "$EXT_DIR" /home/xui/config
        [ -n "$XUI_SO" ] && cp -f "$XUI_SO" "$EXT_DIR/xui.so"
        [ -n "$XUI_LIC" ] && cp -f "$XUI_LIC" /home/xui/config/license
    fi
    rm -rf /tmp/xui_crack /tmp/xui_crack.tar.gz
fi

SO_NEW="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20170718/xui.so"
SO_ACT="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902/xui.so"
if [ -f "$SO_NEW" ] && [ -d "/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902" ]; then
    if [ "$(/home/xui/bin/php/bin/php -n -d "extension=${SO_NEW}" -r 'echo extension_loaded("xui") ? "XUI_OK" : "FAIL";' 2>/dev/null)" = "XUI_OK" ]; then
        [ -f "$SO_ACT" ] && [ ! -f "${SO_ACT}.orig" ] && cp -a "$SO_ACT" "${SO_ACT}.orig"
        rm -f "$SO_ACT"
        cp -f "$SO_NEW" "$SO_ACT"
        chown xui:xui "$SO_ACT"
        chmod 550 "$SO_ACT"
    fi
fi

echo "[6/7] Ajustando permissões e configurando auto-start..."
mkdir -p /home/xui/bin/php/sockets /home/xui/bin/nginx/logs /home/xui/tmp /home/xui/content/streams
chown -R xui:xui /home/xui
rm -f /home/xui/config/credentials

if [ "$IS_DOCKER" -eq 0 ]; then
    if ! grep -q "/home/xui/content/streams" /etc/fstab; then
        cat << 'FSTAB' >> /etc/fstab

tmpfs /home/xui/content/streams tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=90% 0 0
tmpfs /home/xui/tmp tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=6G 0 0
FSTAB
    fi
    mount -a 2>/dev/null || true

    cat << 'SYSCTL' > /etc/sysctl.conf
# XUI.one
net.ipv4.tcp_congestion_control = bbr
net.core.default_qdisc = fq
net.core.somaxconn = 1000000
net.core.netdev_max_backlog = 250000
fs.file-max=20970800
SYSCTL
    sysctl -p >/dev/null 2>&1 || true
    touch /home/xui/config/sysctl.on

    cat << 'SYSTEMD' > /etc/systemd/system/xuione.service
[Unit]
SourcePath=/home/xui/service
Description=XUI.one Service
After=network.target mariadb.service
StartLimitIntervalSec=0

[Service]
Type=simple
User=root
Restart=always
RestartSec=1
ExecStart=/bin/bash /home/xui/service start
ExecStartPost=/bin/bash -c 'sleep 3; ss -tulpn | grep -qE ":80\b" || /home/xui/bin/nginx/sbin/nginx; find /home/xui -name "*.sock" -exec chmod 666 {} + 2>/dev/null || true'
ExecRestart=/bin/bash /home/xui/service restart
ExecStop=/bin/bash /home/xui/service stop

[Install]
WantedBy=multi-user.target
SYSTEMD
    chmod +x /etc/systemd/system/xuione.service
    systemctl daemon-reload
    systemctl enable xuione >/dev/null 2>&1
    systemctl restart xuione
else
    # Entrypoint para auto-start dentro do container Docker (Ubuntu 20.04)
    cat << 'ENTRY' > /usr/local/bin/xui-entrypoint.sh
#!/bin/bash
mkdir -p /run/mysqld /home/xui/bin/php/sockets /home/xui/bin/nginx/logs /home/xui/tmp /home/xui/content/streams
chown -R mysql:mysql /run/mysqld /var/lib/mysql
chown -R xui:xui /home/xui/content/streams /home/xui/tmp /home/xui/bin/php/sockets /home/xui/bin/nginx/logs
service mysql start >/dev/null 2>&1 || service mariadb start >/dev/null 2>&1
service cron start >/dev/null 2>&1 || true
/bin/bash /home/xui/service start &
sleep 5
/home/xui/bin/php/bin/php /home/xui/includes/cli/startup.php >/dev/null 2>&1 || true
if ! ss -tulpn | grep -qE ":80\b"; then
    /home/xui/bin/nginx/sbin/nginx 2>/dev/null || true
fi
find /home/xui -name "*.sock" -exec chmod 666 {} + 2>/dev/null || true
tail -f /dev/null
ENTRY
    chmod +x /usr/local/bin/xui-entrypoint.sh

    echo "[7/7] Iniciando serviços do XUI One no ambiente Ubuntu 20.04..."
    service cron start >/dev/null 2>&1 || true
    /bin/bash /home/xui/service start >/dev/null 2>&1 &
fi

sleep 5
/home/xui/bin/php/bin/php /home/xui/includes/cli/startup.php >/dev/null 2>&1 || true
if ! ss -tulpn | grep -qE ":80\b"; then
    /home/xui/bin/nginx/sbin/nginx 2>/dev/null || true
fi
find /home/xui -name "*.sock" -exec chmod 666 {} + 2>/dev/null || true
INNER_SCRIPT

chmod +x /tmp/xui_inner_install.sh

# ==============================================================================
# DECISÃO: NATIVO (UBUNTU 20.04) OU CONTAINER UBUNTU 20.04 (22.04 / 24.04 / 26.04)
# ==============================================================================
if [ "$OS" = "ubuntu" ] && [ "$VER" = "20.04" ]; then
    echo "▶ Modo Nativo (Ubuntu 20.04) selecionado."
    bash /tmp/xui_inner_install.sh
    rm -f /tmp/xui_inner_install.sh
else
    echo "▶ Ubuntu $VER detectado: instalando XUI One em ambiente Ubuntu 20.04 isolado (Docker)..."
    echo "  (Garante 100% de compatibilidade com canais LIVE, FFmpeg 4.x e monitor.php)"

    for svc in apache2 nginx mariadb mysql xuione; do
        systemctl stop "$svc" 2>/dev/null || true
        systemctl disable "$svc" 2>/dev/null || true
    done

    cat << 'SYSCTL_HOST' > /etc/sysctl.conf
# XUI.one Host Tuning
net.ipv4.tcp_congestion_control = bbr
net.core.default_qdisc = fq
net.core.somaxconn = 1000000
net.core.netdev_max_backlog = 250000
fs.file-max=20970800
SYSCTL_HOST
    sysctl -p >/dev/null 2>&1 || true

    if ! command -v docker >/dev/null 2>&1; then
        echo "▶ Instalando Docker..."
        apt-get update -y >/dev/null 2>&1
        apt-get install -yq docker.io curl >/dev/null 2>&1 || curl -fsSL https://get.docker.com | sh >/dev/null 2>&1
        systemctl enable docker >/dev/null 2>&1
        systemctl start docker
    fi

    docker rm -f xuione >/dev/null 2>&1 || true

    echo "▶ Baixando imagem oficial Ubuntu 20.04 e criando container xuione..."
    docker pull ubuntu:20.04 >/dev/null
    docker run -d \
        --name xuione \
        --restart always \
        --network host \
        --tmpfs /home/xui/content/streams:rw,noatime,nosuid,nodev,noexec,mode=1777 \
        --tmpfs /home/xui/tmp:rw,noatime,nosuid,nodev,noexec,mode=1777,size=6g \
        ubuntu:20.04 \
        /bin/bash -c "if [ -x /usr/local/bin/xui-entrypoint.sh ]; then exec /usr/local/bin/xui-entrypoint.sh; else tail -f /dev/null; fi" >/dev/null

    docker cp /tmp/xui_inner_install.sh xuione:/tmp/xui_inner_install.sh
    rm -f /tmp/xui_inner_install.sh

    docker exec \
        -e URL_XUI="$URL_XUI" \
        -e URL_CRACK="$URL_CRACK" \
        -e URL_LIBSSL="$URL_LIBSSL" \
        -e URL_DB="$URL_DB" \
        xuione bash /tmp/xui_inner_install.sh

    docker exec xuione rm -f /tmp/xui_inner_install.sh
    docker cp xuione:/root/credentials.txt /root/credentials.txt
    docker restart xuione >/dev/null
    sleep 8
fi

echo ""
echo "=========================================================="
echo " ✅ INSTALAÇÃO DO XUI ONE CONCLUÍDA COM SUCESSO!          "
echo "=========================================================="
cat /root/credentials.txt
echo "----------------------------------------------------------"
ss -tulpn | grep -E ":80\b|:3306\b" || true
echo "=========================================================="
