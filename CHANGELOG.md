# Changelog

All notable changes to glpictl. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and glpictl uses
[Semantic Versioning](https://semver.org/): a new major version means you
may have to change your configuration or cron jobs.

## [Unreleased]

## [1.0.0] - 2026-12-10

First public release. glpictl is the successor of the author's private
`upgrade_glpi.sh` (last version 2026.12.03) and `glpi_migrate_layout.sh`.

### Added
- Commands `upgrade`, `check`, `rollback`, `migrate`, `version`, `help`.
- Configuration file `/etc/glpictl/glpictl.conf` (parsed, not executed) and
  per-run overrides via `GLPICTL_<KEY>` environment variables.
- SHA-256 verification of the release tarball against GitHub's asset digest;
  `--no-verify` / `VERIFY_DIGEST=no` to skip it.
- `format=1` line in the `--publish` status file; `--follow` refuses status
  files with an unknown newer format.
- `migrate` handles a stock installation (configuration, files, logs and
  marketplace inside the web root) and moves it to the FHS layout, with
  `--dry-run`. It empties GLPI's cache afterwards, because the compiled
  container holds paths relative to the cache directory.
- PHP-FPM detection for the CLI/web PHP version comparison.
- Message catalogue: all output goes through `_t`, translations can be added
  as `lang/<code>.sh`.
- Unit tests (`tests/run.sh`), shellcheck and release workflow on GitHub Actions.

### Changed (compared to upgrade_glpi.sh)
- All messages and comments in English.
- Root check before taking the lock; `--help` and `--version` work without root.
- Lock file `/run/lock/glpictl.lock`, log `/var/log/glpictl.log`.
- The version file (`VERSION_FILE`, formerly `APPVER_FILE`) is only written
  when configured.
- Console commands without the `glpi:` prefix (removed in GLPI 12).

[Unreleased]: https://github.com/sbeneke/glpictl/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/sbeneke/glpictl/releases/tag/v1.0.0
