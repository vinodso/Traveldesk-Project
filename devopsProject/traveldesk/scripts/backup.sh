#!/usr/bin/env bash
set -euo pipefail

DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5432}"
DB_NAME="${DB_NAME:-traveldesk}"
DB_USER="${DB_USER:-traveldesk}"
PGPASSWORD="${DB_PASSWORD:-secret}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="${SCRIPT_DIR}/../backups"

mkdir -p "$BACKUP_DIR"

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/traveldesk_${TIMESTAMP}.sql.gz"

echo "Starting backup of database '${DB_NAME}' on ${DB_HOST}:${DB_PORT}..."

export PGPASSWORD="$PGPASSWORD"
pg_dump \
    -h "$DB_HOST" \
    -p "$DB_PORT" \
    -U "$DB_USER" \
    -d "$DB_NAME" \
    --no-owner \
    --no-acl \
    --verbose \
    2>&1 | gzip > "$BACKUP_FILE"

SIZE=$(du -sh "$BACKUP_FILE" | cut -f1)
echo "Backup complete."
echo "  File : $BACKUP_FILE"
echo "  Size : $SIZE"
