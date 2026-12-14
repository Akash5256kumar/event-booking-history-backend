FROM php:8.4-fpm-alpine
RUN apk add --no-cache icu-dev libzip-dev oniguruma-dev linux-headers $PHPIZE_DEPS \
 && docker-php-ext-install pdo_mysql intl zip bcmath pcntl opcache
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
WORKDIR /var/www/html
