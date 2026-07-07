#!/usr/bin/env bash
set -euo pipefail

DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5432}"
DB_USER="${DB_USER:-traveldesk}"
PGPASSWORD="${DB_PASSWORD:-secret}"
RESTORE_DB_NAME="${RESTORE_DB:-traveldesk_restore}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="${SCRIPT_DIR}/../backups"

# Resolve backup file: explicit argument or latest in backups/
if [[ -n "${1:-}" ]]; then
    BACKUP_FILE="$1"
else
    BACKUP_FILE=$(ls -t "${BACKUP_DIR}"/*.sql.gz 2>/dev/null | head -1 || true)
    if [[ -z "$BACKUP_FILE" ]]; then
        echo "No backup file found in ${BACKUP_DIR}."
        echo "Usage: $0 [path/to/backup.sql.gz]"
        exit 1
    fi
    echo "No backup file specified — using latest: $BACKUP_FILE"
fi

if [[ ! -f "$BACKUP_FILE" ]]; then
    echo "Backup file not found: $BACKUP_FILE"
    exit 1
fi

echo "Restoring from: $BACKUP_FILE"
echo "Target database: ${RESTORE_DB_NAME} on ${DB_HOST}:${DB_PORT}"

export PGPASSWORD="$PGPASSWORD"

# Drop and recreate the target database
psql \
    -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres \
    -c "DROP DATABASE IF EXISTS ${RESTORE_DB_NAME};" \
    -c "CREATE DATABASE ${RESTORE_DB_NAME};"

# Restore
gunzip -c "$BACKUP_FILE" | psql \
    -h "$DB_HOST" \
    -p "$DB_PORT" \
    -U "$DB_USER" \
    -d "$RESTORE_DB_NAME" \
    --quiet

echo ""
echo "Restore complete. Verifying row counts..."
echo ""

psql \
    -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$RESTORE_DB_NAME" \
    -c "
SELECT 'hotel_bookings' AS table_name, COUNT(*) AS row_count FROM hotel_bookings
UNION ALL
SELECT 'booking_events' AS table_name, COUNT(*) AS row_count FROM booking_events
ORDER BY table_name;
"

echo ""
echo "Spot-check: distinct cities and statuses in hotel_bookings"
psql \
    -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$RESTORE_DB_NAME" \
    -c "SELECT city, status, COUNT(*) FROM hotel_bookings GROUP BY city, status ORDER BY city, status;"

echo ""
echo "Restore verified successfully."
