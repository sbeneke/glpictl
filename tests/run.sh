#!/usr/bin/env bash
#
# Unit tests for glpictl that need neither GLPI nor a database.
# Run as root (config files must be root-owned): sudo tests/run.sh
#
# SPDX-License-Identifier: GPL-3.0-or-later

# Snippets in single quotes are evaluated later in a sub-shell on purpose.
# shellcheck disable=SC2016,SC2015

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
GLPICTL="$HERE/../glpictl"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
pass() { PASS=$((PASS + 1)); printf '  ok    %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf '  FAIL  %s\n' "$1"; [[ -n ${2:-} ]] && printf '        %s\n' "$2"; }

# Runs a snippet in a fresh bash with glpictl sourced. LOG_READY stays 0,
# so nothing is written to a log file.
in_glpictl() { bash -c "set -Eeuo pipefail; source '$GLPICTL'; $1" 2>&1; }

expect() {                            # expect <name> <expected> <actual>
    if [[ $2 == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], got [$3]"; fi
}

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0" >&2; exit 2; }

echo "== command line"
out=$("$GLPICTL" --version);                expect 'version' 'glpictl 1.0.0' "$out"
"$GLPICTL" --help >/dev/null;               expect 'help exits 0' 0 $?
"$GLPICTL" bogus >/dev/null 2>&1;           expect 'unknown argument exits 2' 2 $?
"$GLPICTL" rollback --check >/dev/null 2>&1; expect 'upgrade option on rollback exits 2' 2 $?
"$GLPICTL" upgrade --dry-run >/dev/null 2>&1; expect '--dry-run outside migrate exits 2' 2 $?
"$GLPICTL" upgrade migrate >/dev/null 2>&1; expect 'two commands exit 2' 2 $?
"$GLPICTL" --publish >/dev/null 2>&1;       expect '--publish without file exits 2' 2 $?

out=$(in_glpictl 'parse_args --cron --follow https://x/s.txt; echo "$COMMAND $CRON_MODE $ASSUME_YES $OPT_FOLLOW"')
expect 'legacy options imply upgrade' 'upgrade 1 1 https://x/s.txt' "$out"
out=$(in_glpictl 'parse_args check; echo "$COMMAND $CHECK_ONLY"')
expect 'check = upgrade --check' 'upgrade 1' "$out"
out=$(in_glpictl 'parse_args --rollback; echo "$COMMAND"')
expect '--rollback = rollback' 'rollback' "$out"

echo "== configuration file"
cat > "$TMP/a.conf" <<'EOF'
# comment line
   # indented comment

KEEP_RELEASES = 4        # spaces around = and inline comment
WEB_SERVICE="php8.4-fpm" # quoted, then comment
HEALTH_URL='https://glpi.example.org/#anchor'
CRON_UNIT=
GLPI_LINK=/var/www/glpi/
EOF
chmod 600 "$TMP/a.conf"
out=$(in_glpictl "load_config '$TMP/a.conf'; validate_config; echo \"\$KEEP_RELEASES|\$WEB_SERVICE|\$HEALTH_URL|\$CRON_UNIT|\$GLPI_LINK\"")
expect 'parse values' '4|php8.4-fpm|https://glpi.example.org/#anchor||/var/www/glpi' "$out"

printf 'NOPE=1\n' > "$TMP/b.conf"; chmod 600 "$TMP/b.conf"
in_glpictl "load_config '$TMP/b.conf'" >/dev/null; expect 'unknown key rejected' 1 $?

printf 'this is not valid\n' > "$TMP/c.conf"; chmod 600 "$TMP/c.conf"
in_glpictl "load_config '$TMP/c.conf'" >/dev/null; expect 'malformed line rejected' 1 $?

printf 'KEEP_RELEASES=3\n' > "$TMP/d.conf"; chmod 666 "$TMP/d.conf"
in_glpictl "load_config '$TMP/d.conf'" >/dev/null; expect 'world-writable file rejected' 1 $?

printf 'KEEP_RELEASES=$(touch %s/pwned)\n' "$TMP" > "$TMP/e.conf"; chmod 600 "$TMP/e.conf"
in_glpictl "load_config '$TMP/e.conf'" >/dev/null
[[ ! -e $TMP/pwned ]] && pass 'values are not executed' || fail 'values are not executed'

for v in 'KEEP_RELEASES=x' 'KEEP_RELEASES=1' 'GLPI_LINK=relative/path' 'HEALTH_MODE=maybe' 'VERIFY_DIGEST=perhaps'; do
    printf '%s\n' "$v" > "$TMP/f.conf"; chmod 600 "$TMP/f.conf"
    in_glpictl "load_config '$TMP/f.conf'; validate_config" >/dev/null
    expect "invalid value rejected: $v" 1 $?
done

echo "== environment"
out=$(GLPICTL_KEEP_RELEASES=7 in_glpictl "load_config '$TMP/a.conf'; apply_env_overrides; echo \$KEEP_RELEASES")
expect 'GLPICTL_* overrides the file' 7 "$out"
out=$(PUBLISH_FILE=/srv/s.txt MAJOR_STATE=/dev/null APPVER_FILE=/root/.glpi \
      in_glpictl 'apply_env_overrides; echo "$PUBLISH_FILE|$MAJOR_STATE|$VERSION_FILE"')
expect 'legacy variables of upgrade_glpi.sh' '/srv/s.txt|/dev/null|/root/.glpi' "$out"
out=$(PUBLISH_FILE=/old GLPICTL_PUBLISH_FILE=/new in_glpictl 'apply_env_overrides; echo $PUBLISH_FILE')
expect 'GLPICTL_* beats legacy variable' '/new' "$out"
out=$(in_glpictl 'validate_config; echo $MAJOR_STATE')
expect 'MAJOR_STATE default below BACKUP_DIR' '/var/backups/glpi/.reported-major' "$out"

echo "== status file"
out=$(in_glpictl "PUBLISH_FILE='$TMP/status.txt'; publish 12.0.3 ok; cat '$TMP/status.txt'")
grep -qx 'format=1' <<<"$out"        && pass 'status has format=1'    || fail 'status has format=1' "$out"
grep -qx 'version=12.0.3' <<<"$out"  && pass 'status has version'     || fail 'status has version' "$out"
grep -qx 'status=ok' <<<"$out"       && pass 'status has status'      || fail 'status has status' "$out"
perm=$(stat -c %a "$TMP/status.txt"); expect 'status file is world-readable' 644 "$perm"

echo "== helpers"
out=$(in_glpictl 'url_parts https://glpi.example.org/front/')
expect 'url_parts https' 'glpi.example.org /front/ glpi.example.org 443' "$out"
out=$(in_glpictl 'url_parts http://glpi.example.org:8080')
expect 'url_parts port' 'glpi.example.org:8080 / glpi.example.org 8080' "$out"
out=$(in_glpictl "REL_LIST=(\$'12.0.3\tu3\td3' \$'11.0.14\tu2\td2' \$'10.0.28\tu1\td1'); pick_release 11")
expect 'pick_release same major' $'11.0.14\tu2\td2' "$out"
out=$(in_glpictl "REL_LIST=(\$'12.0.3\tu3\td3' \$'11.0.14\tu2\td2'); pick_release any")
expect 'pick_release any' $'12.0.3\tu3\td3' "$out"

echo "== translations"
mkdir -p "$TMP/lang"
printf "TR['GLPI is up to date.']='GLPI ist aktuell.'\n" > "$TMP/lang/de.sh"
out=$(in_glpictl "LANGUAGE=de; LANG_DIR='$TMP/lang'; load_translations; _t 'GLPI is up to date.'")
expect 'translation is used' 'GLPI ist aktuell.' "$out"
out=$(in_glpictl "LANGUAGE=de; LANG_DIR='$TMP/lang'; load_translations; _t 'Disk space: %s MB free' 42")
expect 'untranslated falls back to English' 'Disk space: 42 MB free' "$out"

echo
echo "$PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
