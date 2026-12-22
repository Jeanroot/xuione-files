#!/bin/bash
# ==============================================================================
# ⚡ Instalador Definitivo XUI One 1.5.12 (Ubuntu 20.04 / 22.04 / 24.04 / 26.04 x86_64)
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
    echo "❌ ERRO: Esta VPS usa arquitetura $ARCH (ARM). O XUI One requer x86_64 (amd64)."
    exit 1
fi

URL_XUI="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui.tar.gz"
URL_CRACK="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/xui_crack.tar.gz"
URL_LIBSSL="https://github.com/Jeanroot/xuione-files/releases/download/v1.5.12/libssl1.1_1.1.1f-1ubuntu2_amd64.deb"
URL_DB=""

export DEBIAN_FRONTEND=noninteractive

MIRRORS=(
    "http://de.archive.ubuntu.com/ubuntu"
    "http://archive.ubuntu.com/ubuntu"
    "http://security.ubuntu.com/ubuntu"
)

baixar_deb() {
    local section="$1"
    local subpath="$2"
    local regex="$3"
    local out="$4"
    for m in "${MIRRORS[@]}"; do
        local url="$m/pool/$section/$subpath/"
        local pkg
        pkg=$(curl -4 -sL "$url" | grep -oE "$regex" | sort -V | tail -n 1)
        if [ -n "$pkg" ]; then
            if curl -4 -fsSL "$url$pkg" -o "$out" && [ -s "$out" ]; then
                return 0
            fi
        fi
    done
    return 1
}

echo "[1/8] Limpando conflitos de porta 80 e instalando pacotes..."
rm -f /var/lib/dpkg/lock-frontend /var/cache/apt/archives/lock /var/lib/dpkg/lock /var/lib/apt/lists/lock
systemctl stop apache2 2>/dev/null || true
systemctl disable apache2 2>/dev/null || true
apt-get remove --purge -y apache2 apache2-bin apache2-utils mysql-server >/dev/null 2>&1 || true
apt-get update -y

for pkg in cpufrequtils iproute2 python3 python3-dev python-is-python3 net-tools dirmngr gpg-agent software-properties-common libmaxminddb0 libmaxminddb-dev mmdb-bin libcurl4 libxslt1-dev libonig-dev e2fsprogs wget curl mariadb-server sysstat alsa-utils v4l-utils certbot iptables-persistent libjpeg-dev libpng-dev xz-utils zip unzip ufw iptables libmcrypt4; do
    apt-get install -yq "$pkg" >/dev/null 2>&1 || true
done

echo "[2/8] Instalando libssl1.1 e bibliotecas de compatibilidade (Ubuntu 24.04/26.04)..."
if [ -n "$URL_LIBSSL" ]; then
    wget -q "$URL_LIBSSL" -O /tmp/libssl1.1.deb
    if [ -s "/tmp/libssl1.1.deb" ]; then
        dpkg -i /tmp/libssl1.1.deb >/dev/null 2>&1 || apt-get install -f -y >/dev/null 2>&1
    fi
    rm -f /tmp/libssl1.1.deb
fi

echo "[3/8] Criando usuário xui e baixando xui.tar.gz..."
if ! id -u xui >/dev/null 2>&1; then
    adduser --system --shell /bin/false --group --disabled-login xui >/dev/null 2>&1
fi
mkdir -p /home/xui /etc/mysql

wget --show-progress -q "$URL_XUI" -O /tmp/xui.tar.gz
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

echo "[4/8] Validando PHP 7.4 (libxml2, libicu, libmcrypt) e NGINX..."
mkdir -p /tmp/xui_libs
if ! /home/xui/bin/php/bin/php -v >/dev/null 2>&1; then
    if baixar_deb "main" "libx/libxml2" 'libxml2_2\.9\.[^"<> ]*_amd64\.deb' /tmp/xui_libs/libxml2.deb; then
        dpkg-deb -x /tmp/xui_libs/libxml2.deb /tmp/xui_libs/ext_xml
        find /tmp/xui_libs/ext_xml -name "libxml2.so.2*" -exec cp -a {} /usr/lib/x86_64-linux-gnu/ \;
        ldconfig
    fi
    ICU_VER=$(ldd /usr/lib/x86_64-linux-gnu/libxml2.so.2 2>/dev/null | grep "not found" | grep -oE 'libicuuc\.so\.[0-9]+' | awk -F. '{print $3}' | head -n 1)
    if [ -n "$ICU_VER" ]; then
        if baixar_deb "main" "i/icu" "libicu${ICU_VER}_[^\"<> ]*_amd64\.deb" /tmp/xui_libs/libicu.deb; then
            dpkg-deb -x /tmp/xui_libs/libicu.deb /tmp/xui_libs/ext_icu
            find /tmp/xui_libs/ext_icu -name "libicu*.so.${ICU_VER}*" -exec cp -a {} /usr/lib/x86_64-linux-gnu/ \;
            ldconfig
        fi
    fi
fi

if ! ldconfig -p | grep -q "libmcrypt.so.4"; then
    if baixar_deb "universe" "libm/libmcrypt" 'libmcrypt4_[^"<> ]*_amd64\.deb' /tmp/xui_libs/libmcrypt4.deb; then
        dpkg-deb -x /tmp/xui_libs/libmcrypt4.deb /tmp/xui_libs/ext_mcrypt
        find /tmp/xui_libs/ext_mcrypt -name "libmcrypt.so.4*" -exec cp -a {} /usr/lib/x86_64-linux-gnu/ \;
        ldconfig
    fi
fi
rm -rf /tmp/xui_libs

if ! /home/xui/bin/nginx/sbin/nginx -t >/dev/null 2>&1; then
    apt-get install -yq nginx-extras >/dev/null 2>&1
    systemctl stop nginx 2>/dev/null || true
    systemctl disable nginx 2>/dev/null || true
    mv /home/xui/bin/nginx/sbin/nginx /home/xui/bin/nginx/sbin/nginx.bak
    cat << 'NGINXWRAP' > /home/xui/bin/nginx/sbin/nginx
#!/bin/bash
if [[ "$*" == *"-c "* ]]; then
    exec /usr/sbin/nginx -p /home/xui/bin/nginx/ "$@"
else
    exec /usr/sbin/nginx -p /home/xui/bin/nginx/ -c /home/xui/bin/nginx/conf/nginx.conf "$@"
fi
NGINXWRAP
    chmod +x /home/xui/bin/nginx/sbin/nginx
fi

NGINX_CONF="/home/xui/bin/nginx/conf/nginx.conf"
if [ -f "$NGINX_CONF" ]; then
    if grep -qE '^\s*user\s+' "$NGINX_CONF"; then
        sed -i -E 's/^\s*user\s+[^;]+;/user xui;/' "$NGINX_CONF"
    else
        sed -i '1i user xui;' "$NGINX_CONF"
    fi
fi

echo "[5/8] Liberando AppArmor e inicializando MariaDB..."
systemctl stop mariadb 2>/dev/null || true
if command -v apparmor_parser >/dev/null 2>&1; then
    mkdir -p /etc/apparmor.d/disable
    for prof in /etc/apparmor.d/*mariadb* /etc/apparmor.d/*mysql*; do
        [ -f "$prof" ] || continue
        ln -sf "$prof" /etc/apparmor.d/disable/ 2>/dev/null || true
        apparmor_parser -R "$prof" 2>/dev/null || true
    done
    systemctl reload apparmor 2>/dev/null || true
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

systemctl restart mariadb
systemctl enable mariadb >/dev/null 2>&1 || true

echo "[6/8] Configurando banco xui, Redis, Sysctl, Systemd e código Admin..."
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

os.system('mariadb -u root -e "DROP DATABASE IF EXISTS xui; CREATE DATABASE xui;"')
os.system('mariadb -u root -e "DROP DATABASE IF EXISTS xui_migrate; CREATE DATABASE xui_migrate;"')
if os.path.exists("/home/xui/bin/install/database.sql"):
    os.system('mariadb -u root xui < "/home/xui/bin/install/database.sql"')

for host in ["localhost", "127.0.0.1"]:
    os.system(f'mariadb -u root -e "DROP USER IF EXISTS \'{rUsername}\'@\'{host}\'; CREATE USER \'{rUsername}\'@\'{host}\' IDENTIFIED BY \'{rPassword}\';"')
    os.system(f'mariadb -u root -e "GRANT ALL PRIVILEGES ON xui.* TO \'{rUsername}\'@\'{host}\' WITH GRANT OPTION;"')
    os.system(f'mariadb -u root -e "GRANT ALL PRIVILEGES ON xui_migrate.* TO \'{rUsername}\'@\'{host}\';"')
    os.system(f'mariadb -u root -e "GRANT ALL PRIVILEGES ON mysql.* TO \'{rUsername}\'@\'{host}\';"')
os.system('mariadb -u root -e "FLUSH PRIVILEGES;"')

os.makedirs("/home/xui/config", exist_ok=True)
with io.open("/home/xui/config/config.ini", "w", encoding="utf-8") as f:
    f.write(f'[XUI]\nhostname    =   "127.0.0.1"\ndatabase    =   "xui"\nport        =   3306\nserver_id   =   1\nlicense     =   "cracked"\n\n[Encrypted]\nusername    =   "{rUsername}"\npassword    =   "{rPassword}"\n')

if "/home/xui/" not in open("/etc/fstab").read():
    with io.open("/etc/fstab", "a", encoding="utf-8") as f:
        f.write("\ntmpfs /home/xui/content/streams tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=90% 0 0\ntmpfs /home/xui/tmp tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=6G 0 0\n")

rSystemd = '''[Unit]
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
ExecStartPost=/bin/bash -c 'sleep 3; ss -tulpn | grep -qE ":80\\b" || /home/xui/bin/nginx/sbin/nginx; find /home/xui -name "*.sock" -exec chmod 666 {} + 2>/dev/null || true'
ExecRestart=/bin/bash /home/xui/service restart
ExecStop=/bin/bash /home/xui/service stop

[Install]
WantedBy=multi-user.target
'''
with io.open("/etc/systemd/system/xuione.service", "w", encoding="utf-8") as f:
    f.write(rSystemd)
os.system("chmod +x /etc/systemd/system/xuione.service && systemctl daemon-reload && systemctl enable xuione >/dev/null 2>&1")

rSysCtl = '''# XUI.one
net.ipv4.tcp_congestion_control = bbr
net.core.default_qdisc = fq
net.core.somaxconn = 1000000
net.core.netdev_max_backlog = 250000
fs.file-max=20970800
'''
with io.open("/etc/sysctl.conf", "w", encoding="utf-8") as f:
    f.write(rSysCtl)
os.system("sysctl -p >/dev/null 2>&1 || true")
open("/home/xui/config/sysctl.on", "w").close()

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
    os.system(f'mariadb -u root -e "USE xui; INSERT INTO access_codes(code, type, enabled, groups) VALUES(\'{rCode}\', 0, 1, \'[1]\');"')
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

echo "[7/8] Importando banco opcional (se informado) e aplicando xui_crack..."
if [ -n "$URL_DB" ]; then
    wget -q "$URL_DB" -O /tmp/xui_db_download
    if [ -s "/tmp/xui_db_download" ]; then
        if file /tmp/xui_db_download | grep -qi "Zip archive"; then
            mkdir -p /tmp/xui_db_ext
            unzip -oq /tmp/xui_db_download -d /tmp/xui_db_ext
            SQL_FILE=$(find /tmp/xui_db_ext -name "*.sql" | head -n 1)
            [ -n "$SQL_FILE" ] && mariadb -u root xui < "$SQL_FILE"
            rm -rf /tmp/xui_db_ext
        else
            mariadb -u root xui < /tmp/xui_db_download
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

# Corrige xui.so caso o xui_crack grave na pasta 20170718 em vez da 20190902 (PHP 7.4)
SO_NEW="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20170718/xui.so"
SO_ACT="/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902/xui.so"
if [ -f "$SO_NEW" ] && [ -d "/home/xui/bin/php/lib/php/extensions/no-debug-non-zts-20190902" ]; then
    if /home/xui/bin/php/bin/php -n -d "extension=${SO_NEW}" -r 'echo extension_loaded("xui") ? "XUI_OK" : "FAIL";' 2>&1 | grep -q "XUI_OK"; then
        echo ">>> Aplicando xui.so corrigido no PHP 7.4..."
        [ -f "$SO_ACT" ] && [ ! -f "${SO_ACT}.orig" ] && cp -a "$SO_ACT" "${SO_ACT}.orig"
        rm -f "$SO_ACT"
        cp -f "$SO_NEW" "$SO_ACT"
        chown xui:xui "$SO_ACT"
        chmod 550 "$SO_ACT"
        pkill -9 php-fpm 2>/dev/null || true
    fi
fi
echo "[8/8] Montando RAM Disk, ajustando permissões e iniciando serviços..."
mount -a 2>/dev/null || true
iptables -F 2>/dev/null || true
iptables -X 2>/dev/null || true
mkdir -p /home/xui/bin/php/sockets /home/xui/bin/nginx/logs /home/xui/tmp
chown -R xui:xui /home/xui
rm -f /home/xui/config/credentials

systemctl restart xuione
sleep 4
/home/xui/bin/php/bin/php /home/xui/includes/cli/startup.php >/dev/null 2>&1 || true
if ! ss -tulpn | grep -qE ":80\b"; then
    /home/xui/bin/nginx/sbin/nginx 2>/dev/null || true
fi
find /home/xui -name "*.sock" -exec chmod 666 {} + 2>/dev/null || true

echo ""
echo "=========================================================="
echo " ✅ INSTALAÇÃO DO XUI ONE CONCLUÍDA COM SUCESSO!          "
echo "=========================================================="
cat /root/credentials.txt
echo "----------------------------------------------------------"
ss -tulpn | grep -E ":80\b|:3306\b"
echo "=========================================================="