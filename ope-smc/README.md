# OPE SMC (Student Management Console)

Student Management Console for the Open Prison Education platform.

## Overview

SMC is the central management interface for OPE, providing tools to manage student accounts, content, and integration with Canvas LMS and OPE Laptops.

## Features

- **User Management:** Import and manage student accounts
- **Document Upload:** Upload documents directly to Canvas
- **Video Management:** Pull YouTube videos for offline conversion
- **Media Library:** Organize and manage media content
- **Document Library:** Central document repository
- **PDF Conversion:** Convert web links to PDF files
- **Canvas Integration:** Sync content with Canvas LMS

## Technical Details

- **Base Image:** Alpine 3.18
- **Framework:** Web2py
- **Port:** 8000
- **SMC release:** set by `SMC_RELEASE` in the `Dockerfile` (a tag of
  [open-prison-education/ope-smc](https://github.com/open-prison-education/ope-smc))

## YouTube downloads

SMC pulls YouTube videos with yt-dlp. Two pieces are needed:

- **`ope-smc-pot-provider`** runs `brainicism/bgutil-ytdlp-pot-provider`, which
  hands yt-dlp a PO token. Without it YouTube answers downloads with HTTP 403.
  It starts with SMC and is reached at `YT_POT_PROVIDER_URL`
  (`http://ope-smc-pot-provider:4416`). It is not published on the host. The
  image is mirrored to `ghcr.io/open-prison-education/bgutil-ytdlp-pot-provider`
  with `ope-smc/update_pot_provider_image.sh` so air-gapped exports include it.
- **`bgutil-ytdlp-pot-provider`** (the yt-dlp plugin) is installed in the
  image at the same version as the provider image tag.

The provider version is set only in the `ope-smc-pot-provider` image tag in
`docker-compose-include.yml`. The SMC build gets it as the `POT_PROVIDER_IMAGE`
build arg, so build SMC with `docker compose build ope-smc` (a plain
`docker build` fails). To upgrade, change that tag, run
`./ope-smc/update_pot_provider_image.sh` to push the mirror, then rebuild and
push `ope-smc`.

`start.sh` upgrades yt-dlp each time the container starts when `is_online` is
enabled in `config.yml` (`IS_ONLINE=1`), because YouTube changes often. Restart
`ope-smc` to pick up a fix. When `is_online` is off the update is skipped and
the version in the image is used. If the update fails, the container still
starts on the installed version.

YouTube downloads run in their own scheduler process (`smc_youtube_scheduler`
in `supervisord.conf`), so a long download does not hold up video conversion
and the other background tasks.

## Configuration

The SMC domain is derived from the `domain` setting in `config.yml`
(e.g. `smc.<domain>`). No separate configuration is needed.

## Usage

Enable SMC in `config.yml` (or via the interactive setup wizard `./setup.sh`).
SMC depends on Canvas, which owns PostgreSQL and Redis (resolved automatically).

```yaml
services:
  - ope-smc
```


```bash
./up.sh
```
