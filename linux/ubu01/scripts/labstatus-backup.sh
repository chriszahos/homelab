#!/usr/bin/env bash
# labstatus-backup.sh - dump the labstatus PostgreSQL database to a compressed file.
# Runs as root from labstatus-backup.timer (daily). Manual run: sudo ./labstatus-backup.sh
# Exit code: 0 = backup written and verified, non-zero = failed (see journalctl).
set -euo pipefail

readonly CONTAINER="labstatus-db-1"
readonly DB_NAME="labstatus"
readonly DB_USER="labstatus"
readonly BACKUP_DIR="/var/backups/labstatus"
readonly KEEP_DAYS=7

if [[ $EUID -ne 0 ]]; then
    echo "Run with sudo: sudo $0" >&2
    exit 2
fi

umask 077                                   # new files and folders: root only
mkdir -p "$BACKUP_DIR"

stamp=$(date '+%Y-%m-%d_%H%M')
target="$BACKUP_DIR/labstatus-$stamp.sql.gz"
tmp="$target.part"
trap 'rm -f "$tmp"' EXIT                    # never leave a half-written file behind
trap 'echo "ERROR: backup failed at line $LINENO" >&2' ERR

echo "Dumping $DB_NAME from $CONTAINER..."
docker exec "$CONTAINER" pg_dump -U "$DB_USER" -d "$DB_NAME" | gzip > "$tmp"

# Verify before trusting it: valid gzip, and pg_dump wrote its end marker
gzip -t "$tmp"
ending=$(zcat "$tmp" | tail -n 10)
if [[ $ending != *"PostgreSQL database dump complete"* ]]; then
    echo "ERROR: dump is incomplete" >&2
    exit 1
fi
mv "$tmp" "$target"
echo "Saved $target ($(du -h "$target" | cut -f1))"

deleted=$(find "$BACKUP_DIR" -name 'labstatus-*.sql.gz' -mtime +"$KEEP_DAYS" -print -delete | wc -l)
echo "Retention: deleted $deleted backup(s) older than $KEEP_DAYS days"
