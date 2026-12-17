ARG PHP_VERSION=8.4
ARG ALPINE_VERSION=3.24

FROM php:${PHP_VERSION}-fpm-alpine${ALPINE_VERSION} AS runtime

LABEL org.opencontainers.image.source="https://github.com/TrucksNL/php-fpm" \
      org.opencontainers.image.description="TrucksNL PHP-FPM base image"

# Exact PHP version (including patch), inherited from the PHP_VERSION env var of the base image.
# (The PHP_VERSION build arg above only holds the minor version and is not in scope in this stage.)
LABEL io.trucksnl.php-version="${PHP_VERSION}"

COPY --link --from=mlocati/php-extension-installer /usr/bin/install-php-extensions /usr/local/bin/

# php-fpm-healthcheck is pinned to a commit instead of master so builds are reproducible.
ARG HEALTHCHECK_REF=283afa16656f92b5457b2d7f59691650f14245a9
RUN apk add --no-cache fcgi \
    && wget --tries=3 -O /usr/local/bin/php-fpm-healthcheck \
    "https://raw.githubusercontent.com/renatomefi/php-fpm-healthcheck/${HEALTHCHECK_REF}/php-fpm-healthcheck" \
    && chmod +x /usr/local/bin/php-fpm-healthcheck

# Enables the /status page used by php-fpm-healthcheck. Copied instead of appended to zz-docker.conf in a RUN step,
# which intermittently failed in CI with "Interrupted system call".
COPY --chmod=644 zz-status.conf /usr/local/etc/php-fpm.d/zz-status.conf

RUN install-php-extensions \
    bcmath \
    exif \
    gd \
    intl \
    mysqli \
    opcache \
    pcntl \
    pdo_mysql \
    sysvsem \
    zip

# excimer (required for Sentry profiling), redis and mongodb are installed with PIE (https://github.com/php/pie)
# instead of PECL, so the build does not depend on pecl.php.net. PIE is only mounted, not kept in the image.
ARG EXCIMER_VERSION=1.2.7
ARG PHPREDIS_VERSION=6.3.0
ARG MONGODB_VERSION=2.5.11
RUN --mount=from=ghcr.io/php/pie:1.5.2-bin,source=/pie,target=/usr/local/bin/pie \
    set -eux; \
    apk add --no-cache libsasl libssl3 snappy zlib zstd-libs; \
    apk add --no-cache --virtual .pie-build-deps $PHPIZE_DEPS cyrus-sasl-dev linux-headers openssl-dev snappy-dev zlib-dev zstd-dev; \
    pie install "wikimedia/excimer:${EXCIMER_VERSION}"; \
    pie install "phpredis/phpredis:${PHPREDIS_VERSION}"; \
    pie install "mongodb/mongodb-extension:${MONGODB_VERSION}"; \
    apk del .pie-build-deps; \
    rm -rf /root/.pie /tmp/*

# Applications that need root (e.g. install-php-extensions) can switch with `USER root`.
USER www-data

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD php-fpm-healthcheck

# Same as runtime, plus git, ssh and Composer for fetching private dependencies (e.g. composer VCS installs).
# CI overrides the runtime stage with the published runtime image (--build-context runtime=docker-image://...),
# so only the layers below are built.
FROM runtime AS build

USER root

RUN apk add --no-cache \
    git \
    openssh

# Composer, pinned to a minor version; patch releases are picked up on rebuild.
COPY --from=composer/composer:2.10-bin /composer /usr/local/bin/composer

# Bitbucket host keys, from https://bitbucket.org/site/ssh (verify against Atlassian's published fingerprints).
# System-wide, so ssh works for any user.
COPY --chmod=644 known_hosts /etc/ssh/ssh_known_hosts

USER www-data
