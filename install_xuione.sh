#!/bin/bash
# ==============================================================================
# ⚡ Instalador Completo XUI One 1.5.12 (Ubuntu 20.04 / 22.04 / 24.04 / 26.04 x86_64)
# ==============================================================================

clear
echo "=========================================================="
echo " ⚡ INICIANDO INSTALAÇÃO AUTOMÁTICA XUI ONE 1.5.12        "
echo "=========================================================="

ARCH=$(uname -m)
OS=$(grep -w ID /etc/os-release | cut -d= -f2 | tr -d '"')
VER=$(grep -w VERSION_ID /etc/os-release | cut -d= -f2 | tr -d '"')
echo "Sistema detectado: $OS $VER ($ARCH)"

if [ "$ARCH" != "x86_64" ]; then
    echo "❌ ERRO: Esta VPS usa arquitetura $ARCH (ARM)."
    echo "O XUI One 1.5.12 funciona apenas em servidores x86_64 (amd64)."
    exit 1
fi

URL_XUI="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui.tar.gz"
URL_CRACK="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui_crack.tar.gz"
URL_LIBSSL="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/libssl1.1_1.1.1f-1ubuntu2_amd64.deb"
URL_DB=""

export DEBIAN_FRONTEND=noninteractive

echo "[1/7] Preparando sistema e instalando dependências..."
rm -f /var/lib/dpkg/lock-frontend /var/cache/apt/archives/lock /var/lib/dpkg/lock /var/lib/apt/lists/lock
apt-get update -y >/dev/null 2>&1
apt-get remove -y mysql-server >/dev/null 2>&1 || true

for pkg in cpufrequtils iproute2 python3 python-is-python3 net-tools dirmngr gpg-agent software-properties-common libmaxminddb0 libmaxminddb-dev mmdb-bin libcurl4 libxslt1-dev libonig-dev e2fsprogs wget curl mariadb-server sysstat alsa-utils v4l-utils certbot iptables-persistent libjpeg-dev libpng-dev xz-utils zip unzip ufw iptables; do
    apt-get install -yq "$pkg" >/dev/null 2>&1 || true
done

echo "[2/7] Instalando libssl1.1 (Ubuntu 22.04 / 24.04 / 26.04)..."
if [ -n "$URL_LIBSSL" ]; then
    wget -q "$URL_LIBSSL" -O /tmp/libssl1.1.deb
    if [ -s "/tmp/libssl1.1.deb" ]; then
        dpkg -i /tmp/libssl1.1.deb >/dev/null 2>&1 || apt-get install -f -y >/dev/null 2>&1
    fi
    rm -f /tmp/libssl1.1.deb
fi

echo "[3/7] Criando utilizador e extraindo XUI One em /home/xui..."
if ! id -u xui >/dev/null 2>&1; then
    adduser --system --shell /bin/false --group --disabled-login xui >/dev/null 2>&1
fi
mkdir -p /home/xui /etc/mysql

wget -q "$URL_XUI" -O /tmp/xui.tar.gz
if [ ! -s "/tmp/xui.tar.gz" ]; then
    echo "❌ Falha ao baixar xui.tar.gz. Verifique a URL da Release no GitHub."
    exit 1
fi
tar -zxf /tmp/xui.tar.gz -C /home/xui/ >/dev/null 2>&1
rm -f /tmp/xui.tar.gz

if [ ! -f "/home/xui/status" ]; then
    echo "❌ Falha ao extrair /home/xui/status. Verifique o pacote xui.tar.gz."
    exit 1
fi

echo "[4/7] Configurando MariaDB (2GB InnoDB) e base de dados..."
python3 - << 'PY_SETUP'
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

rMySQLCnf = '''# XUI
[client]
port                            = 3306

[mysqld_safe]
nice                            = 0

[mysqld]
user                            = mysql
port                            = 3306
basedir                         = /usr
datadir                         = /var/lib/mysql
tmpdir                          = /tmp
lc-messages-dir                 = /usr/share/mysql
skip-external-locking
skip-name-resolve
bind-address                    = *

key_buffer_size                 = 128M
myisam_sort_buffer_size         = 4M
max_allowed_packet              = 64M
myisam-recover-options          = BACKUP
max_length_for_sort_data        = 8192
query_cache_limit               = 0
query_cache_size                = 0
query_cache_type                = 0
expire_logs_days                = 10
max_binlog_size                 = 100M
max_connections                 = 8192
back_log                        = 4096
open_files_limit                = 20240
innodb_open_files               = 20240
max_connect_errors              = 3072
table_open_cache                = 4096
table_definition_cache          = 4096
tmp_table_size                  = 1G
max_heap_table_size             = 1G

innodb_buffer_pool_size         = 2G
innodb_buffer_pool_instances    = 2
innodb_read_io_threads          = 32
innodb_write_io_threads         = 32
innodb_thread_concurrency       = 0
innodb_flush_log_at_trx_commit  = 0
innodb_flush_method             = O_DIRECT
performance_schema              = 0
innodb-file-per-table           = 1
innodb_io_capacity              = 20000
innodb_table_locks              = 0
innodb_lock_wait_timeout        = 0

sql_mode                        = "NO_ENGINE_SUBSTITUTION"

[mariadb]
thread_cache_size               = 8192
thread_handling                 = pool-of-threads
thread_pool_size                = 12
thread_pool_idle_timeout        = 20
thread_pool_max_threads         = 1024

[mysqldump]
quick
quote-names
max_allowed_packet              = 16M

[mysql]

[isamchk]
key_buffer_size                 = 16M
'''

with io.open("/etc/mysql/my.cnf", "w", encoding="utf-8") as f:
    f.write(rMySQLCnf)

os.system("systemctl restart mariadb >/dev/null 2>&1 || service mariadb restart >/dev/null 2>&1")
os.system('mysql -u root -e "DROP DATABASE IF EXISTS xui; CREATE DATABASE IF NOT EXISTS xui;" >/dev/null 2>&1')
os.system('mysql -u root -e "DROP DATABASE IF EXISTS xui_migrate; CREATE DATABASE IF NOT EXISTS xui_migrate;" >/dev/null 2>&1')
if os.path.exists("/home/xui/bin/install/database.sql"):
    os.system('mysql -u root xui < "/home/xui/bin/install/database.sql" >/dev/null 2>&1')

for host in ["localhost", "127.0.0.1"]:
    os.system(f'mysql -u root -e "DROP USER IF EXISTS \'{rUsername}\'@\'{host}\'; CREATE USER \'{rUsername}\'@\'{host}\' IDENTIFIED BY \'{rPassword}\';" >/dev/null 2>&1')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON xui.* TO \'{rUsername}\'@\'{host}\';" >/dev/null 2>&1')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON xui_migrate.* TO \'{rUsername}\'@\'{host}\';" >/dev/null 2>&1')
    os.system(f'mysql -u root -e "GRANT ALL PRIVILEGES ON mysql.* TO \'{rUsername}\'@\'{host}\';" >/dev/null 2>&1')
    os.system(f'mysql -u root -e "GRANT GRANT OPTION ON xui.* TO \'{rUsername}\'@\'{host}\';" >/dev/null 2>&1')
os.system('mysql -u root -e "FLUSH PRIVILEGES;" >/dev/null 2>&1')

os.makedirs("/home/xui/config", exist_ok=True)
rConfig = f'''; XUI Configuration
[XUI]
hostname    =   "127.0.0.1"
database    =   "xui"
port        =   3306
server_id   =   1
license     =   ""

[Encrypted]
username    =   "{rUsername}"
password    =   "{rPassword}"
'''
with io.open("/home/xui/config/config.ini", "w", encoding="utf-8") as f:
    f.write(rConfig)

if "/home/xui/" not in open("/etc/fstab").read():
    with io.open("/etc/fstab", "a", encoding="utf-8") as f:
        f.write("\ntmpfs /home/xui/content/streams tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=90% 0 0\ntmpfs /home/xui/tmp tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=6G 0 0\n")

rSystemd = '''[Unit]
SourcePath=/home/xui/service
Description=XUI.one Service
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
User=root
Restart=always
RestartSec=1
ExecStart=/bin/bash /home/xui/service start
ExecRestart=/bin/bash /home/xui/service restart
ExecStop=/bin/bash /home/xui/service stop

[Install]
WantedBy=multi-user.target
'''
with io.open("/etc/systemd/system/xuione.service", "w", encoding="utf-8") as f:
    f.write(rSystemd)

os.system("chmod +x /etc/systemd/system/xuione.service && systemctl daemon-reload && systemctl enable xuione >/dev/null 2>&1")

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
    os.system(f'mysql -u root -e "USE xui; INSERT INTO access_codes(code, type, enabled, groups) VALUES(\'{rCode}\', 0, 1, \'[1]\');" >/dev/null 2>&1')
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
PY_SETUP

echo "[5/7] Importando banco de dados opcional (se informado)..."
if [ -n "$URL_DB" ]; then
    wget -q "$URL_DB" -O /tmp/xui_db_download
    if [ -s "/tmp/xui_db_download" ]; then
        if file /tmp/xui_db_download | grep -qi "Zip archive"; then
            mkdir -p /tmp/xui_db_ext
            unzip -oq /tmp/xui_db_download -d /tmp/xui_db_ext
            SQL_FILE=$(find /tmp/xui_db_ext -name "*.sql" | head -n 1)
            [ -n "$SQL_FILE" ] && mysql -u root xui < "$SQL_FILE"
            rm -rf /tmp/xui_db_ext
        else
            mysql -u root xui < /tmp/xui_db_download
        fi
    fi
    rm -f /tmp/xui_db_download
fi

echo "[6/7] Aplicando ativação / crack (xui.so + license)..."
mount -a >/dev/null 2>&1 || true
chown -R xui:xui /home/xui
systemctl start xuione >/dev/null 2>&1 || true
sleep 5

if [ -n "$URL_CRACK" ]; then
    rm -rf /tmp/xui_crack
    mkdir -p /tmp/xui_crack
    wget -q "$URL_CRACK" -O /tmp/xui_crack.tar.gz
    if [ -s "/tmp/xui_crack.tar.gz" ]; then
        tar -xzf /tmp/xui_crack.tar.gz -C /tmp/xui_crack >/dev/null 2>&1
        systemctl stop xuione >/dev/null 2>&1 || true
        XUI_SO=$(find /tmp/xui_crack -name "xui.so" | head -n 1)
        XUI_LIC=$(find /tmp/xui_crack -name "license" | head -n 1)
        EXT_DIR=$(find /home/xui/bin/php/lib/php/extensions -maxdepth 1 -type d -name "no-debug-*" 2>/dev/null | head -n 1)
        [ -z "$EXT_DIR" ] && EXT_DIR="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902"
        mkdir -p "$EXT_DIR" /home/xui/config
        [ -n "$XUI_SO" ] && cp -f "$XUI_SO" "$EXT_DIR/xui.so"
        [ -n "$XUI_LIC" ] && cp -f "$XUI_LIC" /home/xui/config/license
        sed -i 's/^license.*/license     =   "cracked"/g' /home/xui/config/config.ini
    fi
    rm -rf /tmp/xui_crack /tmp/xui_crack.tar.gz
fi

echo "[7/7] Iniciando serviços e liberando portas..."
iptables -F >/dev/null 2>&1 || true
iptables -X >/dev/null 2>&1 || true
chown -R xui:xui /home/xui
systemctl restart xuione >/dev/null 2>&1
/home/xui/bin/php/bin/php /home/xui/includes/cli/startup.php >/dev/null 2>&1 || true
/home/xui/bin/nginx/sbin/nginx -s reload >/dev/null 2>&1 || true

echo ""
echo "=========================================================="
echo " ✅ INSTALAÇÃO DO XUI ONE CONCLUÍDA COM SUCESSO!          "
echo "=========================================================="
cat /root/credentials.txt
echo "----------------------------------------------------------"
echo "Arquivo salvo em: /root/credentials.txt"
echo "=========================================================="