#!/usr/bin/env bash
# orders-backup: logical dump (pg_dump -Fc) + config archive, verified, with retention.
# Installed by Ansible to /usr/local/sbin/orders-backup. Run as root (cron) .
set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:-/var/backups/orders}"
RETAIN_DAYS="${RETAIN_DAYS:-7}"
LOG=/var/log/orders-backup.log
PROM_DIR=/var/lib/prometheus/node-exporter

exec >>"$LOG" 2>&1
trap 'echo "[$(date '+%Y-%m-%dT%H:%M:%S%z')] backup FAILED (line $LINENO)"' ERR

echo "[$(date '+%Y-%m-%dT%H:%M:%S%z')] backup start"
START=$(date +%s)
TS=$(date +%Y%m%d_%H%M%S)
umask 077
mkdir -p "$BACKUP_DIR"

DUMP="$BACKUP_DIR/orders_${TS}.dump"
FILES="$BACKUP_DIR/files_${TS}.tar.gz"

sudo -u postgres pg_dump -Fc --dbname=orders > "$DUMP.tmp"
mv "$DUMP.tmp" "$DUMP"
# verify the archive is readable
sudo -u postgres pg_restore --list < "$DUMP" > /dev/null

tar --warning=no-file-changed -czf "$FILES" -C / \
  etc/nginx etc/orders-app opt/orders-app etc/ssh/sshd_config.d etc/fail2ban/jail.d etc/netplan

( cd "$BACKUP_DIR" && sha256sum "$(basename "$DUMP")" > "$(basename "$DUMP").sha256" \
  && sha256sum "$(basename "$FILES")" > "$(basename "$FILES").sha256" )

find "$BACKUP_DIR" -maxdepth 1 -type f -name '*_*' -mtime +"$RETAIN_DAYS" -delete

NOW=$(date +%s)
echo "$NOW" > "$BACKUP_DIR/.last_success"
chmod 0644 "$BACKUP_DIR/.last_success"

if [[ -d "$PROM_DIR" ]]; then
  SIZE=$(stat -c %s "$DUMP")
  {
    echo "orders_backup_last_success_timestamp_seconds $NOW"
    echo "orders_backup_duration_seconds $((NOW - START))"
    echo "orders_backup_dump_size_bytes $SIZE"
  } > "$PROM_DIR/orders_backup.prom.$$"
  chmod 0644 "$PROM_DIR/orders_backup.prom.$$"
  mv "$PROM_DIR/orders_backup.prom.$$" "$PROM_DIR/orders_backup.prom"
fi

echo "[$(date '+%Y-%m-%dT%H:%M:%S%z')] backup ok: $(basename "$DUMP") ($(stat -c %s "$DUMP") bytes) in $((NOW - START))s"
