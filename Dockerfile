FROM vixns/php-nginx:7.4.33 AS php-patch

COPY CVE-2026-109618-109619.patch /usr/src/php-fix.patch

# Rebuild PHP 7.4.33 with the EOL backport of CVE-2026-109618 and CVE-2026-109619.
# Bullseye LTS ended 2026-08-31; pin the last snapshot so apt still resolves.
RUN set -eux; \
    printf '%s\n' \
      'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/20260831T000000Z bullseye main' \
      'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian-security/20260831T000000Z bullseye-security main' \
      > /etc/apt/sources.list; \
    rm -rf /etc/apt/sources.list.d; \
    echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99no-check-valid; \
    apt-get update; \
    apt-get install -y --no-install-recommends --allow-downgrades \
      $PHPIZE_DEPS patch \
      libcurl4=7.74.0-1.3+deb11u16 \
      libargon2-dev libcurl4-openssl-dev libonig-dev libreadline-dev libsodium-dev \
      libsqlite3-dev libssl-dev libxml2-dev zlib1g-dev \
    ; \
    export CFLAGS="$PHP_CFLAGS" CPPFLAGS="$PHP_CPPFLAGS" LDFLAGS="$PHP_LDFLAGS"; \
    configureOptions="$(php-config --configure-options)"; \
    docker-php-source extract; \
    cd /usr/src/php; \
    patch -p1 --forward --no-backup-if-mismatch < /usr/src/php-fix.patch; \
    mkdir -p /out/usr/src; \
    tar -cJf /out/usr/src/php.tar.xz -C /usr/src --exclude=.docker-delete-me \
      --transform 's,^php,php-7.4.33,' php; \
    debMultiarch="$(dpkg-architecture --query DEB_BUILD_MULTIARCH)"; \
    if [ ! -e /usr/include/curl ] && [ ! -e /usr/local/include/curl ]; then \
      ln -sT "/usr/include/$debMultiarch/curl" /usr/local/include/curl; \
    fi; \
    ./configure $configureOptions; \
    make -j "$(nproc)"; \
    make INSTALL_ROOT=/out install-sapi install-binaries install-build \
      install-headers install-programs install-modules; \
    find /out -type f -perm '/0111' -exec strip --strip-all '{}' + || :

FROM vixns/php-nginx:7.4.33
WORKDIR /data/htdocs

COPY --from=php-patch /out/usr/local/bin /usr/local/bin
COPY --from=php-patch /out/usr/local/sbin /usr/local/sbin
COPY --from=php-patch /out/usr/local/include /usr/local/include
COPY --from=php-patch /out/usr/local/lib /usr/local/lib
COPY --from=php-patch /out/usr/src/php.tar.xz /usr/src/php.tar.xz

COPY nginx.conf /etc/nginx/conf.d/nginx.conf

# https://www.drupal.org/node/3060/release
ENV DRUPAL_VERSION 7.103
ENV DRUPAL_MD5 9330ed0dd9926e82b06afb9cf236d5f6

RUN set -eux; \
    printf '%s\n' \
      'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/20260831T000000Z bullseye main' \
      'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian-security/20260831T000000Z bullseye-security main' \
      > /etc/apt/sources.list; \
    rm -rf /etc/apt/sources.list.d; \
    echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99no-check-valid; \
    rm -f /usr/src/php.tar.xz.asc; \
    apt-get update; \
    apt-get install --no-install-recommends --allow-downgrades -y default-libmysqlclient-dev default-mysql-client git \
      libicu-dev libmcrypt-dev libzip-dev libonig-dev \
      libfreetype-dev libjpeg62-turbo-dev libpng-dev libjpeg-dev libwebp-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install gd pdo_mysql sockets intl zip mbstring; \
    pecl install mcrypt; \
    docker-php-ext-enable mcrypt; \
    dpkg --purge libfreetype-dev libjpeg62-turbo-dev libjpeg-dev libpng-dev libwebp-dev; \
    apt-get autoremove -y; \
    rm -rf /var/lib/apt/lists/*; \
    curl -sL https://github.com/drush-ops/drush/releases/download/8.4.11/drush.phar -o /usr/local/bin/drush; \
    chmod 755 /usr/local/bin/drush; \
    curl -fSL "http://ftp.drupal.org/files/projects/drupal-${DRUPAL_VERSION}.tar.gz" -o drupal.tar.gz; \
    echo "${DRUPAL_MD5} *drupal.tar.gz" | md5sum -c -; \
    tar -xz --strip-components=1 -f drupal.tar.gz; \
    rm drupal.tar.gz; \
    chown -R www-data:www-data sites
