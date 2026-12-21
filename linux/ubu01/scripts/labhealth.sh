#!/usr/bin/env bash
# labhealth.sh - health check for UBU01 and the labstatus service.
# Usage:     sudo ./labhealth.sh
# Exit code: 0 = all checks passed, 1 = at least one check failed, 2 = not run as root.
set -euo pipefail

readonly DISK_LIMIT=80                                  # max % used on /
readonly HEALTH_URL="http://192.168.114.30:8080/health"
readonly CONTAINERS=(labstatus-app-1 labstatus-db-1)
readonly DC_NAME="dc01.lab.local"

failures=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }

if [[ $EUID -ne 0 ]]; then
    echo "Run with sudo: sudo $0" >&2
    exit 2
fi

# 1. Disk space on /
used=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
if (( used < DISK_LIMIT )); then
    pass "Disk / ${used}% used (limit ${DISK_LIMIT}%)"
else
    fail "Disk / ${used}% used (limit ${DISK_LIMIT}%)"
fi

# 2. Firewall
if grep -q '^Status: active' <<< "$(ufw status)"; then
    pass "ufw is active"
else
    fail "ufw is not active"
fi

# 3. Time sync (Kerberos needs the clock within 5 minutes of DC01)
if [[ $(timedatectl show --property=NTPSynchronized --value) == "yes" ]]; then
    pass "Clock is synchronised"
else
    fail "Clock is not synchronised"
fi

# 4. DNS: can we find the domain controller?
if getent hosts "$DC_NAME" > /dev/null; then
    pass "DNS resolves $DC_NAME"
else
    fail "DNS cannot resolve $DC_NAME"
fi

# 5. Containers healthy
for c in "${CONTAINERS[@]}"; do
    status=$(docker inspect --format '{{.State.Status}}/{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$c" 2> /dev/null || echo "missing")
    if [[ $status == "running/healthy" ]]; then
        pass "Container $c is healthy"
    else
        fail "Container $c is $status"
    fi
done

# 6. The web service answers
if grep -q '"status":"ok"' <<< "$(curl --fail --silent --max-time 5 "$HEALTH_URL" || true)"; then
    pass "labstatus answers at $HEALTH_URL"
else
    fail "labstatus does not answer at $HEALTH_URL"
fi

echo "----"
if (( failures == 0 )); then
    echo "All checks passed"
    exit 0
fi
echo "${failures} check(s) failed"
exit 1
