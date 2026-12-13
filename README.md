# Práctica: Despliegue de WordPress sobre pila LEMP con HTTPS, hardening y WPScan

## Índice

1. [Introducción](#1-introducción)
2. [Infraestructura y estructura del proyecto](#2-infraestructura-y-estructura-del-proyecto)
3. [Aprovisionamiento paso a paso](#3-aprovisionamiento-paso-a-paso)
   - [3.1. Vagrantfile y variables de entorno (.env)](#31-vagrantfile-y-variables-de-entorno-env)
   - [3.2. Pila LEMP (provision/lemp.sh)](#32-pila-lemp-provisionlempsh)
   - [3.3. Instalación y configuración de WordPress (provision/wordpress.sh)](#33-instalación-y-configuración-de-wordpress-provisionwordpresssh)
   - [3.4. HTTPS, redirección y HTTP/2 (provision/https.sh)](#34-https-redirección-y-http2-provisionhttpssh)
   - [3.5. Refuerzo de seguridad (provision/hardening.sh)](#35-refuerzo-de-seguridad-provisionhardeningsh)
4. [Informe de auditoría con WPScan](#4-informe-de-auditoría-con-wpscan)
5. [Problemas encontrados y soluciones](#5-problemas-encontrados-y-soluciones)
6. [Screencast de demostración](#6-screencast-de-demostración)
7. [Bibliografía](#7-bibliografía)

---

## 1. Introducción

En esta práctica se automatiza el despliegue completo del gestor de contenidos **WordPress** sobre una pila **LEMP** (Linux, Nginx, MariaDB y PHP-FPM) utilizando **Vagrant** y **VirtualBox**, de modo que toda la infraestructura y los servicios queden operativos ejecutando únicamente `vagrant up`, sin intervención manual posterior.

El entorno desplegado incluye:
- **Máquina virtual:** Debian 12 (`debian/bookworm64`) con hostname `lempImanol`, 2048 MB de RAM y 1 vCPU.
- **Redirección de puertos:** puerto `8080` del anfitrión al `80` del invitado (HTTP) y puerto `8443` al `443` (HTTPS).
- **Seguridad y auditoría:** certificado autofirmado con extensión SAN para `localhost`, redirección automática de HTTP a HTTPS, soporte HTTP/2, bastión del servidor y auditoría previa y posterior mediante **WPScan**.

![Estado de la máquina y puertos en escucha](img/1_estado_servicios.png)

---

## 2. Infraestructura y estructura del proyecto

El repositorio se organiza en los siguientes ficheros y directorios:

```text
lemp-wordpress/
├── Vagrantfile
├── .env.example
├── .gitignore
├── README.md
├── provision/
│   ├── lemp.sh
│   ├── wordpress.sh
│   ├── https.sh
│   └── hardening.sh
└── img/
    ├── 1_estado_servicios.png
    ├── 2_https_http2.png
    ├── 3_certificado.png
    ├── 4_wpscan_antes.png
    ├── 5_wpscan_despues.png
    ├── 6_usuarios_plugins.png
    └── 7_seguridad_panel.png
```

---

## 3. Aprovisionamiento paso a paso

### 3.1. Vagrantfile y variables de entorno (.env)

El fichero `Vagrantfile` define la máquina `lempImanol` a partir de la imagen `debian/bookworm64`, establece el reenvío de puertos (`8080 -> 80` y `8443 -> 443`) y lanza de forma secuencial los cuatro scripts de aprovisionamiento ubicados en `provision/`.

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.boot_timeout = 600

  config.vm.define "lempImanol" do |vm|
    vm.vm.hostname = "lempImanol"
    vm.vm.network "forwarded_port", guest: 80, host: 8080
    vm.vm.network "forwarded_port", guest: 443, host: 8443

    vm.vm.provider "virtualbox" do |vb|
      vb.gui = true
      vb.memory = "2048"
      vb.cpus = 1
    end

    vm.vm.provision "shell", path: "provision/lemp.sh"
    vm.vm.provision "shell", path: "provision/wordpress.sh"
    vm.vm.provision "shell", path: "provision/https.sh"
    vm.vm.provision "shell", path: "provision/hardening.sh"
  end
end
```

Todas las credenciales y parámetros de configuración (nombre de la base de datos, usuario, contraseñas, URL, título del sitio y usuarios de WordPress) se almacenan en el fichero `.env` (ignorado por Git mediante `.gitignore`) y se documentan en `.env.example`.

---

### 3.2. Pila LEMP (`provision/lemp.sh`)

Este script actualiza los repositorios e instala **Nginx**, **MariaDB** y **PHP-FPM** junto con las extensiones necesarias para WordPress (`php-mysql`, `php-curl`, `php-gd`, `php-intl`, `php-mbstring`, `php-xml` y `php-zip`).

Configuraciones realizadas en el script:
1. **Tamaño de subida de 64 MB:** modifica `upload_max_filesize = 64M` y `post_max_size = 64M` en `php.ini`, y añade `client_max_body_size 64M;` en `/etc/nginx/nginx.conf`.
2. **Aislamiento de MariaDB:** establece `bind-address = 127.0.0.1` en `/etc/mysql/mariadb.conf.d/50-server.cnf` para que el motor de base de datos escuche únicamente en la interfaz local.
3. **Base de datos y usuario:** crea la base de datos `wordpress` (`utf8mb4_unicode_ci`) y un usuario dedicado con permisos exclusivos sobre ella.

---

### 3.3. Instalación y configuración de WordPress (`provision/wordpress.sh`)

Descarga **WP-CLI** en `/usr/local/bin/wp` para automatizar toda la instalación y parametrización del CMS sin utilizar el asistente gráfico:

1. Descarga el núcleo de WordPress en `/var/www/html`, genera `wp-config.php`, ejecuta `wp core install` con la URL `https://localhost:8443` y el título personalizado (`Web de Imanol`), e instala y activa el paquete de idioma `es_ES`.
2. Configura la zona horaria `Europe/Madrid` y la estructura de enlaces permanentes `/%postname%/`.
3. Instala y activa el tema **Astra** y los plugins **Limit Login Attempts Reloaded** y **WP Super Cache**.
4. Crea la cuenta de administración (`imanol_admin`) y tres usuarios adicionales con los roles de **editor**, **autor** y **colaborador**, además de publicar una página y dos entradas de ejemplo.
5. Asigna la propiedad recursiva a `www-data:www-data` y aplica permisos estrictos: `755` en directorios, `644` en ficheros y `640` en `wp-config.php`.

![Usuarios y plugins configurados con WP-CLI](img/6_usuarios_plugins.png)

---

### 3.4. HTTPS, redirección y HTTP/2 (`provision/https.sh`)

Genera mediante `openssl` un certificado autofirmado RSA de 2048 bits válido por 365 días para `localhost`, incorporando la extensión **Subject Alternative Name (SAN)** (`DNS:localhost,IP:127.0.0.1`).

En `/etc/nginx/sites-available/default` se definen dos bloques `server`:
- **Puerto 80 (HTTP):** redirige permanentemente (`301`) cualquier petición a `https://$host:8443$request_uri` para conservar el puerto mapeado en el equipo anfitrión.
- **Puerto 443 (HTTPS):** habilita `ssl` y `http2` utilizando el certificado generado, sirviendo WordPress y su panel de administración sin contenido mixto.

![Redirección a HTTPS y comprobación de HTTP/2](img/2_https_http2.png)

![Datos del certificado autofirmado con SAN](img/3_certificado.png)

---

### 3.5. Refuerzo de seguridad (`provision/hardening.sh`)

Aplica las medidas de bastión sobre Nginx y WordPress:
1. **Ocultación de versión de Nginx:** activa `server_tokens off;` en `/etc/nginx/nginx.conf`.
2. **Bloqueo del editor de código:** establece `DISALLOW_FILE_EDIT` a `true` en `wp-config.php` mediante WP-CLI para impedir la modificación de temas y plugins desde el panel web.
3. **Eliminación de ficheros informativos:** borra `readme.html` y `license.txt` de `/var/www/html` y configura Nginx para devolver `404` ante cualquier solicitud a dichas rutas.
4. **Bloqueo de ficheros sensibles:** deniega el acceso HTTP directo a `xmlrpc.php` y `wp-config.php` mediante `deny all;`.

![Verificación de la eliminación del editor de archivos y error 404 en readme.html](img/7_seguridad_panel.png)

---

## 4. Informe de auditoría con WPScan

Antes de ejecutar `provision/hardening.sh` se lanzó una auditoría inicial con el comando:

```bash
wpscan --url https://localhost --disable-tls-checks --enumerate u,vp,vt
```

![Resultado de WPScan antes del refuerzo](img/4_wpscan_antes.png)

Tras aplicar `provision/hardening.sh`, se repitió exactamente el mismo escaneo para verificar la mitigación de los hallazgos:

![Resultado de WPScan después del refuerzo](img/5_wpscan_despues.png)

| Hallazgo | Riesgo | Medida aplicada | Resultado después |
| :--- | :--- | :--- | :--- |
| Exposición de la versión del servidor web en la cabecera HTTP (`Server: nginx/1.22.1`) | Medio | Activación de `server_tokens off;` en `/etc/nginx/nginx.conf` | La cabecera HTTP muestra únicamente `Server: nginx`, ocultando la versión |
| Ficheros informativos accesibles (`readme.html` y `license.txt`) que revelan detalles del CMS | Bajo | Eliminación física de ambos archivos y regla `return 404;` en Nginx | Las peticiones a `/readme.html` devuelven `404 Not Found` y WPScan ya no los detecta |
| Interfaz `xmlrpc.php` habilitada y expuesta a peticiones externas | Medio | Bloqueo en Nginx mediante `location = /xmlrpc.php { deny all; }` | El acceso a `/xmlrpc.php` devuelve `403 Forbidden` y deja de figurar activo |
| Edición de archivos PHP de temas y plugins permitida desde el escritorio web | Alto | Configuración de `DISALLOW_FILE_EDIT` a `true` en `wp-config.php` | Desaparece la opción *Editor de archivos* en los menús *Apariencia* y *Plugins* |
| Ausencia de límite de intentos fallidos de inicio de sesión en `/wp-login.php` | Alto | Instalación y activación del plugin `limit-login-attempts-reloaded` | Bloqueo automático temporal de direcciones IP tras superar el límite de intentos fallidos |

---

## 5. Problemas encontrados y soluciones

1. **Duplicación de directivas en Nginx al reaprovisionar:** al ejecutar `vagrant provision` por segunda vez, el comando `sed` volvía a insertar `client_max_body_size 64M;` en `nginx.conf`, generando el error `directive is duplicate`. **Solución:** se protegió la inserción comprobando previamente con `grep -q "client_max_body_size"` antes de modificar el fichero.
2. **Error de localización en WP-CLI:** el comando `wp core download --locale=es_ES` devolvía `Error: The requested locale (es_ES) was not found`. **Solución:** se descargó primero el núcleo base (`wp core download`) y a continuación se instaló y activó el idioma con `wp language core install es_ES --activate`.
3. **Incompatibilidad de versión de PHP con un plugin:** la versión actual de `contact-form-7` exigía PHP 8.3, mientras que Debian 12 instala PHP 8.2 por defecto. **Solución:** se sustituyó por `wp-super-cache`, compatible con PHP 8.2.
4. **Permisos de lectura de `wp-config.php` al ejecutar WP-CLI:** al ejecutar comandos `wp` como usuario `vagrant` se producía `Permission denied` debido a los permisos `640` asignados a `www-data`. **Solución:** se ejecutaron los comandos mediante `sudo -u www-data wp ...`.
5. **Expansión de caracteres en `sed` dentro de `hardening.sh`:** al usar comillas dobles en Bash para insertar expresiones regulares con `$` en Nginx, el intérprete expandía el símbolo como variable vacía. **Solución:** se utilizaron comillas simples (`'...'`) en la expresión de `sed` y se añadió una comprobación con `grep -q` para garantizar su idempotencia.

---

## 6. Screencast de demostración

- **Vídeo con la comprobación funcional completa:** [Enlace al screencast](PEGA_AQUI_EL_ENLACE_DE_TU_VIDEO)

---

## 7. Bibliografía

- Documentación oficial de Vagrant y proveedor VirtualBox: https://developer.hashicorp.com/vagrant/docs
- Documentación oficial de WP-CLI: https://developer.wordpress.org/cli/commands/
- Documentación oficial de Nginx (módulos HTTP, SSL y HTTP/2): https://nginx.org/en/docs/
- Repositorio y documentación oficial de WPScan: https://github.com/wpscanteam/wpscan
- **Uso de herramientas de Inteligencia Artificial:** se utilizó **Gemini** (Google) el **13 de diciembre de 2026** como apoyo para estructurar los scripts de aprovisionamiento Bash, depurar errores de sintaxis en `sed` e incompatibilidades de versión de PHP con plugins de WordPress, y organizar la tabla del informe de auditoría.
