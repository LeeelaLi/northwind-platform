#!/usr/bin/env bash
# orders-healthcheck: exit 0 = OK, 1 = WARN, 2 = CRIT
# usage: orders-healthcheck [--quiet]     (--quiet prints only WARN/CRIT lines + summary)
set -u

QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1
STATUS=0

ok()   { [[ $QUIET -eq 1 ]] || echo "OK    $*"; }
warn() { echo "WARN  $*"; if [[ $STATUS -lt 1 ]]; then STATUS=1; fi; }
crit() { echo "CRIT  $*"; STATUS=2; }

# --- thresholds (RPO is 4h: backup older than 4h = CRIT) ---
DISK_WARN=80;  DISK_CRIT=90
MEM_WARN=15;   MEM_CRIT=8          # % MemAvailable
BACKUP_WARN=12600; BACKUP_CRIT=14400   # seconds (3.5h / 4h)
BACKUP_MARKER=/var/backups/orders/.last_success

# 1. services
for svc in ssh nginx orders-app postgresql fail2ban prometheus-node-exporter; do
  if systemctl is-active --quiet "$svc"; then ok "service $svc active"; else crit "service $svc NOT active"; fi
done

# 2. listening ports
for port in 22 80 5432 8000 9100; do
  if ss -ltnH "( sport = :$port )" | grep -q .; then ok "port $port listening"; else crit "port $port NOT listening"; fi
done

# 3. end-to-end HTTP check through nginx
read -r code ttotal < <(curl -s -m 3 -o /dev/null -w '%{http_code} %{time_total}\n' http://127.0.0.1/health || echo "000 0")
if [[ "$code" != "200" ]]; then
  crit "GET /health returned HTTP $code"
elif awk -v t="$ttotal" 'BEGIN{exit !(t>1.0)}'; then
  warn "GET /health slow: ${ttotal}s"
else
  ok "GET /health 200 in ${ttotal}s"
fi

# 4. disk
for m in / /var; do
  used=$(df -P "$m" | awk 'NR==2{gsub("%","",$5); print $5}')
  if   [[ $used -ge $DISK_CRIT ]]; then crit "disk $m at ${used}%"
  elif [[ $used -ge $DISK_WARN ]]; then warn "disk $m at ${used}%"
  else ok "disk $m at ${used}%"; fi
done

# 5. memory
avail=$(awk '/MemAvailable/{a=$2} /MemTotal/{t=$2} END{printf "%d", a*100/t}' /proc/meminfo)
if   [[ $avail -le $MEM_CRIT ]]; then crit "memory available ${avail}%"
elif [[ $avail -le $MEM_WARN ]]; then warn "memory available ${avail}%"
else ok "memory available ${avail}%"; fi

# 6. load average vs cores
cores=$(nproc); load1=$(awk '{print $1}' /proc/loadavg)
if   awk -v l="$load1" -v c="$cores" 'BEGIN{exit !(l>c*3)}'; then crit "load1 $load1 on $cores cores"
elif awk -v l="$load1" -v c="$cores" 'BEGIN{exit !(l>c*1.5)}'; then warn "load1 $load1 on $cores cores"
else ok "load1 $load1 on $cores cores"; fi

# 7. backup freshness
if [[ -r "$BACKUP_MARKER" ]]; then
  age=$(( $(date +%s) - $(cat "$BACKUP_MARKER") ))
  if   [[ $age -ge $BACKUP_CRIT ]]; then crit "last backup ${age}s ago (RPO breached)"
  elif [[ $age -ge $BACKUP_WARN ]]; then warn "last backup ${age}s ago"
  else ok "last backup ${age}s ago"; fi
else
  crit "no backup marker at $BACKUP_MARKER"
fi

case $STATUS in 0) label=OK;; 1) label=WARNING;; *) label=CRITICAL;; esac
echo "$(date -Is) SUMMARY $label (exit $STATUS)"
exit $STATUS
