# syntax=docker/dockerfile:1
#
# Self-contained OSPOS image. A fresh clone builds with:
#     docker compose build
# Stages:
#   vendor  - Composer (PHP) dependencies, production only
#   assets  - npm dependencies + gulp build (CSS/JS bundles, menu icons, licenses)
#   ospos   - runtime image (PHP 8.2 + Apache) with the application, vendor/ and built assets
#   ospos_dev - ospos plus Xdebug and a host-matching user, used by docker-compose.dev.yml

# ---------------------------------------------------------------------------
# 1. PHP dependencies
# ---------------------------------------------------------------------------
FROM composer:2 AS vendor

WORKDIR /app
COPY composer.json composer.lock ./
# Platform extensions are provided by the runtime image; they are not needed to resolve packages here.
RUN composer install --no-dev --no-interaction --no-progress --no-scripts --optimize-autoloader --ignore-platform-reqs

# ---------------------------------------------------------------------------
# 2. Front-end assets (npm + gulp). gulp also runs `composer licenses`, so PHP and Composer are needed here.
# ---------------------------------------------------------------------------
FROM node:22-bookworm-slim AS assets

RUN apt-get update \
    && apt-get install -y --no-install-recommends php8.2-cli php8.2-xml php8.2-mbstring php8.2-intl php8.2-bcmath php8.2-gd php8.2-curl php8.2-zip git ca-certificates \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .
COPY --from=vendor /app/vendor ./vendor
RUN npm run build

# ---------------------------------------------------------------------------
# 3. Runtime image
# ---------------------------------------------------------------------------
FROM php:8.2-apache AS ospos
LABEL maintainer="jekkos"

RUN apt-get update && apt-get install -y --no-install-recommends \
    libicu-dev \
    libgd-dev \
    && docker-php-ext-install mysqli bcmath intl gd \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && a2enmod rewrite \
    && printf '%s\n' \
        '<IfModule mpm_prefork_module>' \
        '    StartServers              2' \
        '    MinSpareServers           1' \
        '    MaxSpareServers           3' \
        '    MaxRequestWorkers         8' \
        '    MaxConnectionsPerChild    500' \
        '</IfModule>' > /etc/apache2/conf-available/ospos-low-memory.conf \
    && a2enconf ospos-low-memory

RUN echo "date.timezone = \"\${PHP_TIMEZONE}\"" > /usr/local/etc/php/conf.d/timezone.ini \
    && echo "expose_php = Off" > /usr/local/etc/php/conf.d/security.ini

WORKDIR /app
COPY . /app
# Composer packages and the built assets are taken from the build stages, so the image never depends on host build output.
COPY --from=vendor /app/vendor /app/vendor
# gulp injects the hashed bundle links into header.php and writes the bundles, icons and license file.
COPY --from=assets /app/public/resources /app/public/resources
COPY --from=assets /app/public/images/menubar /app/public/images/menubar
COPY --from=assets /app/public/license /app/public/license
COPY --from=assets /app/app/Views/partial/header.php /app/app/Views/partial/header.php

RUN --mount=type=bind,from=composer:2,source=/usr/bin/composer,target=/usr/local/bin/composer \
    composer --no-interaction --no-plugins --no-scripts check-platform-reqs --lock --no-dev

RUN mkdir -p /app/writable/cache /app/writable/logs /app/writable/session /app/writable/backup /app/writable/debugbar /app/writable/uploads/item_pics /app/public/uploads/item_pics \
    && chown -R root:www-data /app \
    && chmod -R go-w,o= /app \
    && chown -R www-data:www-data /app/writable /app/public/uploads \
    && chmod 750 /app/writable/logs /app/writable/uploads /app/writable/cache /app/public/uploads /app/public/uploads/item_pics \
    && chmod 640 /app/writable/uploads/importCustomers.csv \
    && ln -s /app/*[^public] /var/www \
    && rm -rf /var/www/html \
    && ln -nsf /app/public /var/www/html

FROM ospos AS ospos_dev

ARG USERID
ARG GROUPID

RUN echo "Adding user uid $USERID with gid $GROUPID"
RUN ( addgroup --gid $GROUPID ospos || true ) && ( adduser --uid $USERID --gid $GROUPID ospos )

RUN yes | pecl install xdebug \
    && echo "zend_extension=$(find /usr/local/lib/php/extensions/ -name xdebug.so)" > /usr/local/etc/php/conf.d/xdebug.ini \
    && echo "xdebug.mode=debug" >> /usr/local/etc/php/conf.d/xdebug.ini \
    && echo "xdebug.remote_autostart=off" >> /usr/local/etc/php/conf.d/xdebug.ini
