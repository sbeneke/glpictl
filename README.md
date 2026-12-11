# glpictl

**Keep a self-hosted GLPI up to date, safely - from cron, with a staging system first.**

[Deutsch](README.de.md)

glpictl is a single Bash script that upgrades a [GLPI](https://glpi-project.org/)
installation to the newest release of its major version: it backs up the
database, verifies the release tarball, unpacks it next to the running one,
switches over atomically and checks that GLPI still answers. A staging system
can go first and publish its result; production only follows versions that
went through cleanly there.

> Unofficial project. Not affiliated with or endorsed by Teclib' or the GLPI
> project. "GLPI" is a trademark of Teclib'.

## Features

- **Patch upgrades within the installed major version**, e.g. 12.0.2 -> 12.0.3.
  A new major version is reported once and only installed with `--allow-major`.
- **Staging first**: `--publish` on the staging system, `--follow` on production.
- **Atomic switch** between releases via a symlink, so a failed unpack or a
  requirements problem never touches the running installation.
- **Backups** of database and configuration before every upgrade.
- **SHA-256 check** of the release tarball against the digest GitHub publishes.
- **Health check** before and after, locally or through your reverse proxy.
- **Rollback** of the files in seconds (the database needs the dump, see below).
- **migrate**: moves an existing installation to the layout above
  (configuration, files, logs and marketplace outside the web root, as
  recommended by GLPI), with a dry run first.
- Silent in cron when there is nothing to do, so mail only arrives when
  something happened.

## How it works

```mermaid
flowchart LR
    GH[(GitHub releases<br/>glpi-project/glpi)]
    subgraph Staging["Staging system, 04:17"]
        S[glpictl upgrade --cron<br/>--publish status.txt]
    end
    subgraph Production["Production system, 06:47"]
        P[glpictl upgrade --cron<br/>--follow https://staging/status.txt]
    end
    GH -->|newest patch release| S
    S -->|"version=12.0.3<br/>status=ok"| ST[(status.txt via HTTP)]
    ST --> P
    GH -->|exactly that version| P
```

One upgrade run:

```mermaid
flowchart TD
    A[Compare installed version with GitHub releases] -->|up to date| Z[exit 0, silent in cron]
    A -->|newer patch release| B[Preflight: disk space, PHP, GLPI cron, health check before]
    B --> C[Backup: mysqldump + configuration]
    C --> D[Download, verify SHA-256, unpack into a new release directory]
    D --> E[Check system requirements of the new release]
    E --> F[Maintenance mode on, switch symlink]
    F --> G[database:update]
    G --> H[Clear cache, resume plugins, maintenance mode off, reload web server]
    H --> I[Health check after]
    I -->|ok| J[Publish status=ok, remove old releases]
    I -->|failed| K[Publish status=failed, exit 1, recovery hints]
```

If anything fails **before** the database schema is updated, glpictl switches
back automatically and production is unchanged. Once the schema has been
updated, old code would no longer work on it, so glpictl stops, leaves
maintenance mode on and tells you how to go forward or back.

## Requirements

- Linux with Bash 4.4+, GNU coreutils, `systemctl`
- `php` (CLI), `mysql`/`mysqldump` (MariaDB or MySQL client), `wget`, `curl`,
  `jq`, `rsync`, `tar`, `sha256sum`, `sudo`
- GLPI installed from the official tarball. Tested with GLPI 12; GLPI 10
  and 11 should work, reports welcome. Not for distribution packages, Docker images or
  installations managed by other tools.
- Runs as root.

## Layout

| Path | Purpose | Setting |
|---|---|---|
| `/opt/glpi` | symlink to the active release, document root is `/opt/glpi/public` | `GLPI_LINK` |
| `/opt/glpi-releases/glpi-<version>-<timestamp>` | unpacked releases | `RELEASES_DIR` |
| `/etc/glpi` | configuration (`config_db.php`, keys, `local_define.php`) | `CONFIG_DIR` |
| `/var/lib/glpi/files` | documents, sessions, cache ... | `VAR_DIR` |
| `/var/lib/glpi/marketplace` | plugins installed from the marketplace | `MARKETPLACE_DIR` |
| `/var/log/glpi` | GLPI's logs | `GLPI_LOG_DIR` |
| `/var/backups/glpi` | database dumps and configuration backups | `BACKUP_DIR` |

Plugins installed by hand stay in `plugins/` inside the release (GLPI does not
support moving that directory); glpictl carries them over on every upgrade.

## Installation

```sh
wget https://github.com/sbeneke/glpictl/releases/latest/download/glpictl
wget https://github.com/sbeneke/glpictl/releases/latest/download/SHA256SUMS
sha256sum --check --ignore-missing SHA256SUMS
install -m 0755 -o root -g root glpictl /usr/local/sbin/glpictl

install -d -m 0755 /etc/glpictl
wget -O /etc/glpictl/glpictl.conf \
  https://github.com/sbeneke/glpictl/releases/latest/download/glpictl.conf.example
chmod 0600 /etc/glpictl/glpictl.conf
```

## Quick start

1. **Look at your installation.** If GLPI lives somewhere else than
   `/opt/glpi`, set `GLPI_LINK` in `/etc/glpictl/glpictl.conf` first
   (e.g. `GLPI_LINK=/var/www/glpi`).

   ```sh
   glpictl migrate --dry-run
   ```

2. **Move it to the expected layout** (takes a backup, uses maintenance mode,
   takes seconds). Make a VM/container snapshot first if you can.

   ```sh
   glpictl migrate
   ```

   Then check the hints it prints (web server must follow symlinks, document
   root, `open_basedir`, cron path).

3. **See whether an upgrade is available**, then run one by hand:

   ```sh
   glpictl check
   glpictl upgrade
   ```

4. **Automate it** with cron or a systemd timer, see [examples](examples/).

## Commands

| Command | |
|---|---|
| `glpictl upgrade` | upgrade to the newest release of the installed major version |
| `glpictl check` | only compare versions (same as `upgrade --check`) |
| `glpictl rollback` | switch back to the previous release (files only) |
| `glpictl migrate` | move the installation to the expected layout |
| `glpictl version` / `help` | |

Options for `upgrade`: `--check`, `--cron` (unattended, silent when nothing
to do), `--yes` (unattended, verbose), `--allow-major`, `--publish FILE`,
`--follow URL`, `--no-verify` (skip the SHA-256 check).
Options for `migrate`: `--dry-run`, `--yes`.
Global: `-c FILE` / `--config FILE`.

**Exit codes:** `0` ok or up to date, `1` error, `2` usage error,
`3` new major version available (reported once per version).

## Configuration

`/etc/glpictl/glpictl.conf` holds `KEY=value` lines. The file is parsed, not
executed, must be owned by root and must not be writable by others. See
[examples/glpictl.conf.example](examples/glpictl.conf.example) for all
settings and their defaults. Any setting can be overridden for one run with
an environment variable `GLPICTL_<KEY>`.

## Staging and production

On the staging system, publish the result of every run to a file the web
server serves:

```sh
glpictl upgrade --cron --publish /var/www/html/glpi-status.txt
```

```
format=1
version=12.0.3
status=ok
date=2026-12-10T04:17:44+0100
host=glpi-test.example.org
script=glpictl 1.0.0
```

On production, a few hours later:

```sh
glpictl upgrade --cron --follow https://glpi-test.example.org/glpi-status.txt
```

Production only upgrades to exactly the version the staging system reports
with `status=ok`. If the staging system is unreachable, reports `failed` or
uses a newer status format, production does not upgrade and cron mails the
reason.

## When something goes wrong

- **Before the schema update** (download, requirements, switch): glpictl
  rolls back by itself. Nothing to do.
- **After the schema update**: maintenance mode stays on. Either fix forward
  (look at `/var/log/glpi` and `/var/log/glpictl.log`), or go back
  completely:

  ```sh
  # credentials: see /etc/glpi/config_db.php
  gunzip -c /var/backups/glpi/glpi-db-<old version>-<timestamp>.sql.gz | mysql -u <user> -p <database>
  glpictl rollback
  ```

- The staging system keeps reporting `failed` until a later run succeeds,
  so production stays where it is.

## Coming from upgrade_glpi.sh

glpictl is the published successor of the author's `upgrade_glpi.sh`.
Calls without a command still work (`glpictl --cron --follow URL`,
`glpictl --rollback`), and so do the environment variables `PUBLISH_FILE`,
`FOLLOW_URL`, `MAJOR_STATE` and `APPVER_FILE` (now `VERSION_FILE`).
Differences: the lock file is `/run/lock/glpictl.lock`, the log is
`/var/log/glpictl.log`, and the version file is no longer written unless
`VERSION_FILE` is set.

## Translations

Messages are English. Translations can be added as `lang/<code>.sh` without
touching the logic, see [lang/README.md](lang/README.md).

## How this was made

glpictl was written with substantial help from **Claude**, an AI model by
Anthropic: large parts of the code, the tests and this documentation were
generated by Claude and reviewed, tested and run in production by the
author. Commits carry a `Co-Authored-By` line accordingly. The requirements
and design come from running a staging and a production GLPI with automatic
upgrades; the author reviews, tests and operates the tool.

## License

[GPL-3.0-or-later](LICENSE). Copyright (C) 2026 Sebastian Beneke.
