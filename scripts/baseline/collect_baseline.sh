#!/usr/bin/env bash
# collect_baseline.sh - inventory + idle/load baseline for the migration assessment.
# Run ON THE VM as root:  sudo bash collect_baseline.sh [output_parent_dir]
# From your Mac:          ssh orders-onprem 'sudo bash -s' < scripts/baseline/collect_baseline.sh
# Env: SAMPLE_SECS=60 (length of each sampling phase)
set -uo pipefail

SAMPLE_SECS="${SAMPLE_SECS:-60}"
OUT="${1:-/tmp}/baseline-$(hostname)-$(date +%Y%m%d-%H%M)"
mkdir -p "$OUT"
cd "$OUT"

run() { local name="$1"; shift; { echo "# $*"; bash -c "$*" 2>&1; } > "$name.txt" || true; }

echo "[1/4] static inventory"
run os          'cat /etc/os-release; uname -a'
run cpu         'lscpu'
run memory      'free -m; echo; swapon --show'
run disks       'df -hT; echo; lsblk -f'
run network     'ip -br a; echo; ip route'
run listening   'ss -tulpn'
run services    'systemctl list-units --type=service --state=running --no-pager'
run timers      'systemctl list-timers --no-pager'
run cron        'crontab -l -u root; ls -l /etc/cron.d /etc/cron.daily'
run users       "getent passwd | awk -F: '\$3>=1000 && \$3<65000'; echo; getent group nw-admin nw-ops nw-audit"
run firewall    'ufw status verbose'
run fail2ban    'fail2ban-client status sshd'
run packages    "dpkg-query -W -f='\${Package} \${Version}\n' nginx postgresql\* python3-flask python3-psycopg2 gunicorn prometheus-node-exporter ufw fail2ban 2>/dev/null | sort"
run timesync    'timedatectl'
run app-files   'ls -lR /opt/orders-app /etc/orders-app | sed "s/DB_PASSWORD=.*/DB_PASSWORD=<redacted>/"'

echo "[2/4] database facts"
run db-size     "sudo -u postgres psql -d orders -c \"SELECT pg_size_pretty(pg_database_size('orders')) AS db_size\""
run db-tables   "sudo -u postgres psql -d orders -c \"SELECT relname, n_live_tup FROM pg_stat_user_tables ORDER BY relname\""
run db-settings "sudo -u postgres psql -d orders -c \"SELECT name, setting, unit FROM pg_settings WHERE name IN ('shared_buffers','work_mem','max_connections','effective_cache_size','listen_addresses','server_version')\""
sudo -u postgres psql -d orders -Atc \
  "SELECT 'customers|'||count(*) FROM customers UNION ALL SELECT 'products|'||count(*) FROM products
   UNION ALL SELECT 'orders|'||count(*) FROM orders UNION ALL SELECT 'order_items|'||count(*) FROM order_items" \
  > rowcounts.txt 2>&1 || true

echo "[3/4] idle sampling (${SAMPLE_SECS}s)"
vmstat 1 "$SAMPLE_SECS" > idle_vmstat.txt &
iostat -x 1 "$SAMPLE_SECS" > idle_iostat.txt &
wait

echo "[4/4] load sampling (${SAMPLE_SECS}s, ApacheBench -> /orders)"
vmstat 1 "$SAMPLE_SECS" > load_vmstat.txt &
iostat -x 1 "$SAMPLE_SECS" > load_iostat.txt &
ab -k -c 20 -t $((SAMPLE_SECS - 5)) "http://127.0.0.1/orders?limit=20" > load_ab.txt 2>&1 || true
wait

avg_vmstat() { awk 'NR>2{us+=$13; sy+=$14; id+=$15; wa+=$16; n++} END{if(n) printf "us=%.1f%% sy=%.1f%% idle=%.1f%% iowait=%.1f%%", us/n, sy/n, id/n, wa/n}' "$1"; }
ab_val()     { grep -E "$1" load_ab.txt | head -1 | awk "$2"; }

{
  echo "# Baseline summary - $(hostname) - $(date -Is)"
  echo
  echo "| Item | Value |"
  echo "|---|---|"
  echo "| OS | $(. /etc/os-release; echo "$PRETTY_NAME") |"
  echo "| vCPU | $(nproc) |"
  echo "| Memory (MB) | $(free -m | awk '/Mem:/{print $2}') |"
  echo "| Root disk used | $(df -h / | awk 'NR==2{print $3" of "$2" ("$5")"}') |"
  echo "| Database size | $(sudo -u postgres psql -d orders -Atc "SELECT pg_size_pretty(pg_database_size('orders'))" 2>/dev/null) |"
  echo "| Idle CPU (avg ${SAMPLE_SECS}s) | $(avg_vmstat idle_vmstat.txt) |"
  echo "| Memory used (idle, MB) | $(free -m | awk '/Mem:/{print $3}') |"
  echo "| Load CPU (avg ${SAMPLE_SECS}s) | $(avg_vmstat load_vmstat.txt) |"
  echo "| Load: requests/sec | $(ab_val 'Requests per second' '{print $4}') |"
  echo "| Load: p50 / p95 / p99 (ms) | $(grep -E '^ +(50|95|99)%' load_ab.txt | awk '{printf "%s ", $2}') |"
  echo "| Load: failed requests | $(ab_val 'Failed requests' '{print $3}') |"
  echo "| DB connections now | $(sudo -u postgres psql -Atc 'SELECT count(*) FROM pg_stat_activity' 2>/dev/null) |"
} > summary.md

echo
echo "Done. Output: $OUT"
echo "Copy to your Mac:  scp -r orders-onprem:$OUT evidence/baseline/   (then review & redact before commit)"
