#!/bin/bash
set -ex
source /vagrant/.env

# Actualizar e instalar Nginx, MariaDB y PHP-FPM con extensiones para WordPress
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y nginx mariadb-server php-fpm php-mysql php-curl php-gd php-intl php-mbstring php-xml php-zip unzip curl

# Configurar subida de 64 MB en PHP-FPM
PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')
PHP_INI="/etc/php/${PHP_VER}/fpm/php.ini"
sed -i "s/^upload_max_filesize = .*/upload_max_filesize = 64M/" $PHP_INI
sed -i "s/^post_max_size = .*/post_max_size = 64M/" $PHP_INI
systemctl restart php${PHP_VER}-fpm

# Configurar subida de 64 MB en Nginx
grep -q "client_max_body_size" /etc/nginx/nginx.conf || sed -i "/http {/a \    client_max_body_size 64M;" /etc/nginx/nginx.conf
systemctl restart nginx

# Asegurar MariaDB solo en localhost (127.0.0.1) y crear BD y usuario
sed -i "s/^bind-address.*/bind-address = 127.0.0.1/" /etc/mysql/mariadb.conf.d/50-server.cnf
systemctl restart mariadb

mysql -u root <<EOF
DROP DATABASE IF EXISTS ${DB_NAME};
CREATE DATABASE ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
DROP USER IF EXISTS '${DB_USER}'@'localhost';
CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
EOF