#!/bin/bash
set -ex

# 1. Ocultar versión de Nginx (server_tokens off)
sed -i "s/# server_tokens off;/server_tokens off;/" /etc/nginx/nginx.conf

# 2. Prohibir edición de temas y plugins desde el panel de WordPress
wp config set DISALLOW_FILE_EDIT true --raw --path=/var/www/html --allow-root

# 3. Eliminar ficheros con información innecesaria (readme.html, license.txt)
rm -f /var/www/html/readme.html /var/www/html/license.txt

# 4. Bloquear acceso web a readme.html, license.txt, xmlrpc.php y wp-config.php
if ! grep -q "xmlrpc.php" /etc/nginx/sites-available/default; then
  sed -i '/location ~ \\.php\$/i \    location ~* ^/(readme\\.html|license\\.txt)/?$ { return 404; }\n    location = /xmlrpc.php { deny all; }\n    location = /wp-config.php { deny all; }\n' /etc/nginx/sites-available/default
fi

# Asegurar permisos tras modificar wp-config.php
chown www-data:www-data /var/www/html/wp-config.php
chmod 640 /var/www/html/wp-config.php

nginx -t
systemctl restart nginx