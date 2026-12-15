#!/usr/bin/env bash
# orders-restore: restore the orders database from a pg_dump -Fc file and report timing.
# usage: sudo orders-restore /path/to/orders_YYYYmmdd_HHMMSS.dump
set -euo pipefail

DUMP="${1:?usage: orders-restore <dump-file>}"
[[ -f "$DUMP" ]] || { echo "dump not found: $DUMP" >&2; exit 1; }

START=$(date +%s)
echo "== restore start $(date -Is) from $DUMP"

if [[ -f "$DUMP.sha256" ]]; then
  ( cd "$(dirname "$DUMP")" && sha256sum -c "$(basename "$DUMP").sha256" )
fi
runuser -u postgres -- pg_restore --list < "$DUMP" > /dev/null   # fail early on a corrupt file

STOPPED=0
if systemctl is-active --quiet orders-app; then
  systemctl stop orders-app
  STOPPED=1
fi

runuser -u postgres -- pg_restore --clean --if-exists --no-owner --exit-on-error \
  --dbname=orders < "$DUMP"
runuser -u postgres -- psql -d orders -qc "ANALYZE"

if [[ "$STOPPED" == "1" ]]; then
  systemctl start orders-app
fi

echo "== row counts after restore"
runuser -u postgres -- psql -d orders -Atc \
  "SELECT 'customers|'||count(*) FROM customers UNION ALL
   SELECT 'products|'||count(*) FROM products UNION ALL
   SELECT 'orders|'||count(*) FROM orders UNION ALL
   SELECT 'order_items|'||count(*) FROM order_items"
echo "== restore finished in $(( $(date +%s) - START ))s"
