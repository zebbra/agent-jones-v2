#!/usr/bin/env bash
# aj-logcheck.sh - read-only log check of the Agent Jones replicas after a switch-over.
#
# Usage:  ./aj-logcheck.sh [compose-dir]
#         default compose-dir: /opt/aj/agent-jones-v2/docker-compose/parallel_loadbalanced
#
# Run about 10 min after "docker compose up". Expect 0 tracebacks.
# Normal: many "WARNING ... unknown vendor" (netaddr does not know the OUI),
# single "ERROR ... read test failed : No SNMP response" (device unreachable),
# "skipping ARP entry" (incomplete ARP entries, skipped since 1.4.1).
set -u
dir=${1:-/opt/aj/agent-jones-v2/docker-compose/parallel_loadbalanced}
cd "$dir" || exit 1

echo "== replicas"
docker compose ps --format '{{.Name}} {{.Image}} {{.Status}}' 2>/dev/null
# only the agent-jones service (not traefik-agent-jones, whose name also contains "agent-jones")
containers=$(docker compose ps --format '{{.Name}}' agent-jones 2>/dev/null)
[ -z "$containers" ] && { echo "no agent-jones containers found in $dir"; exit 1; }

echo "== tracebacks / skipped ARP entries per replica"
for c in $containers; do
  docker exec "$c" sh -c 'echo "'"$c"': $(grep -c Traceback /var/log/aj/aj.log) tracebacks, $(grep -c "skipping ARP entry" /var/log/aj/aj.log) skipped ARP entries"'
done

echo "== log levels of all \"error\" hits"
for c in $containers; do
  echo "-- $c"
  docker exec "$c" grep -iE "error|traceback" /var/log/aj/aj.log | awk -F' - ' '{print $4}' | sed 's/ *$//' | grep . | sort | uniq -c
done

echo "== ERROR lines (prefix = replica number)"
for c in $containers; do
  docker exec "$c" grep " - ERROR" /var/log/aj/aj.log | cut -c1-200 | sed "s/^/${c##*-}: /"
done

echo "== last requests (should be recent)"
first=$(echo "$containers" | head -1)
[ -n "$first" ] && docker exec "$first" tail -n 3 /var/log/aj/actions.log | cut -c1-160

echo "== leftover test containers (should be empty)"
docker ps -a --filter name=aj-test --filter name=aj-old --format '{{.Names}} {{.Image}} {{.Status}}'

echo
echo "Show a traceback: docker exec <container> grep -B2 -A60 'Exception on' /var/log/aj/aj.log"
