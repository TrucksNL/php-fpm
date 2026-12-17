# TrucksNL PHP-FPM container image

[![Docker Image CI](https://github.com/TrucksNL/php-fpm/actions/workflows/docker-image.yml/badge.svg?branch=main)](https://github.com/TrucksNL/php-fpm/actions/workflows/docker-image.yml)

## Image variants

Every PHP/Alpine combination is published in two variants. Both run as `www-data` by default.

| Tag | Contents | Use for |
|-----|----------|---------|
| `8.4-alpine3.24` | PHP-FPM, extensions, healthcheck | Final runtime images |
| `8.4-alpine3.24-build` | Runtime plus `git`, `openssh`, Composer and pinned Bitbucket host keys | Build stages, e.g. `composer install` with VCS dependencies |

The same suffix applies to the `-v<run>` and `-alpine-latest` tags, e.g. `8.4-alpine-latest-build`.

## Exact PHP version

The tags above follow the PHP minor version. To see which exact PHP version (including patch) an image contains:

- Each image has an `io.trucksnl.php-version` label: `docker inspect --format '{{ index .Config.Labels "io.trucksnl.php-version" }}' <image>`
- Each published image also gets an extra tag with the exact version, e.g. `8.4.5-alpine3.24` and `8.4.5-alpine3.24-build`. These tags stay put, while `8.4-alpine3.24` moves to the newest patch release.
- The CI run summary lists the exact version of every published image.

Example multi-stage build:

```dockerfile
FROM ghcr.io/trucksnl/php-fpm:8.4-alpine-latest-build AS vendor
COPY composer.* ./
RUN --mount=type=ssh composer install --no-dev

FROM ghcr.io/trucksnl/php-fpm:8.4-alpine-latest
COPY --from=vendor --chown=www-data:www-data /var/www/html/vendor ./vendor
COPY . .
```

The images run as `www-data`. Switch to root where needed (e.g. `install-php-extensions`), then switch back:

```dockerfile
USER root
RUN install-php-extensions xsl
USER www-data
```

## PHP extensions

Bundled extensions (`bcmath`, `exif`, `gd`, `intl`, `mysqli`, `opcache`, `pcntl`, `pdo_mysql`, `sysvsem`, `zip`) are installed with `install-php-extensions`.

`excimer` (required for [Sentry profiling](https://docs.sentry.io/platforms/php/profiling/)), `redis` and `mongodb` are installed with [PIE](https://github.com/php/pie) at pinned versions, so builds do not depend on `pecl.php.net`.
