#!/bin/bash
set -ex
source /vagrant/.env

# Instalar WP-CLI
curl -sO https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
chmod +x wp-cli.phar
mv wp-cli.phar /usr/local/bin/wp

# Limpiar directorio web y descargar WordPress
rm -rf /var/www/html/*
wp core download --path=/var/www/html --allow-root

# Crear wp-config.php e instalar WordPress
wp config create --path=/var/www/html --dbname="$DB_NAME" --dbuser="$DB_USER" --dbpass="$DB_PASS" --dbhost="127.0.0.1" --allow-root
wp core install --path=/var/www/html --url="$WP_URL" --title="$WP_TITLE" --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASS" --admin_email="$WP_ADMIN_EMAIL" --skip-email --allow-root

# Instalar y activar el idioma español
wp language core install es_ES --activate --path=/var/www/html --allow-root

# Instalar y activar un tema distinto y 2 plugins (incluyendo límite de intentos de login)
wp theme install astra --activate --path=/var/www/html --allow-root
wp plugin install limit-login-attempts-reloaded wp-super-cache --activate --path=/var/www/html --allow-root

# Crear los 3 usuarios adicionales (editor, autor y colaborador)
wp user create "$EDITOR_USER" "$EDITOR_EMAIL" --role=editor --user_pass="$EDITOR_PASS" --path=/var/www/html --allow-root
wp user create "$AUTHOR_USER" "$AUTHOR_EMAIL" --role=author --user_pass="$AUTHOR_PASS" --path=/var/www/html --allow-root
wp user create "$CONTRIB_USER" "$CONTRIB_EMAIL" --role=contributor --user_pass="$CONTRIB_PASS" --path=/var/www/html --allow-root

# Crear 1 página y 2 entradas
wp post create --post_type=page --post_title="Sobre mí" --post_content="Página de presentación de Imanol." --post_status=publish --path=/var/www/html --allow-root
wp post create --post_type=post --post_title="Primera entrada de prueba" --post_content="Contenido de la primera entrada." --post_status=publish --path=/var/www/html --allow-root
wp post create --post_type=post --post_title="Segunda entrada de prueba" --post_content="Contenido de la segunda entrada." --post_status=publish --path=/var/www/html --allow-root

# Propietario y permisos estrictos (carpetas 755, ficheros 644, wp-config.php 640)
chown -R www-data:www-data /var/www/html
find /var/www/html -type d -exec chmod 755 {} \;
find /var/www/html -type f -exec chmod 644 {} \;
chmod 640 /var/www/html/wp-config.php