#!/usr/bin/env bash
# smoke_test.sh - run on your MAC after a (re)build.
# usage: scripts/ops/smoke_test.sh [ssh_host] [base_url] [expected_rowcounts_file]
set -euo pipefail

HOST="${1:-orders-onprem}"
URL="${2:-http://192.168.56.10}"
EXPECT="${3:-evidence/baseline/rowcounts.txt}"
fail=0

check() { if "$@"; then echo "PASS  $DESC"; else echo "FAIL  $DESC"; fail=1; fi; }

DESC="/health reports ok"
check bash -c "curl -fsS -m 5 '$URL/health' | python3 -c 'import sys,json; sys.exit(0 if json.load(sys.stdin)[\"status\"]==\"ok\" else 1)'"
DESC="/orders returns rows"
check bash -c "curl -fsS -m 5 '$URL/orders?limit=3' | python3 -c 'import sys,json; sys.exit(0 if json.load(sys.stdin)[\"count\"]==3 else 1)'"
DESC="/orders/1 returns items"
check bash -c "curl -fsS -m 5 '$URL/orders/1' | python3 -c 'import sys,json; sys.exit(0 if len(json.load(sys.stdin)[\"items\"])>0 else 1)'"

if [[ -f "$EXPECT" ]]; then
  got=$(ssh "$HOST" "sudo -u postgres psql -d orders -Atc \"SELECT 'customers|'||count(*) FROM customers UNION ALL SELECT 'products|'||count(*) FROM products UNION ALL SELECT 'orders|'||count(*) FROM orders UNION ALL SELECT 'order_items|'||count(*) FROM order_items\"")
  DESC="row counts match $EXPECT"
  check test "$got" = "$(cat "$EXPECT")"
else
  echo "SKIP  row-count comparison ($EXPECT not found)"
fi

ssh "$HOST" 'sudo /usr/local/sbin/orders-healthcheck' || true
exit $fail
