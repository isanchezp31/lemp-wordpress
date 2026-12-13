#!/bin/bash
set -ex

# Generar certificado autofirmado válido para localhost (con SAN)
mkdir -p /etc/nginx/ssl
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/localhost.key \
  -out /etc/nginx/ssl/localhost.crt \
  -subj "/C=ES/ST=Extremadura/L=Merida/O=ASIR/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"

PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')

# Configurar VirtualHost HTTP (redirección a puerto 8443) y HTTPS con HTTP/2
cat > /etc/nginx/sites-available/default <<EOF
server {
    listen 80 default_server;
    server_name localhost;
    return 301 https://\$host:8443\$request_uri;
}

server {
    listen 443 ssl http2 default_server;
    server_name localhost;

    ssl_certificate /etc/nginx/ssl/localhost.crt;
    ssl_certificate_key /etc/nginx/ssl/localhost.key;

    root /var/www/html;
    index index.php index.html;

    location / {
        try_files \$uri \$uri/ /index.php?\$args;
    }

    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php${PHP_VER}-fpm.sock;
    }
}
EOF

nginx -t
systemctl restart nginx