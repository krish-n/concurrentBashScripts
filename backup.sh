#!/bin/bash
# Backup script for workflow database and logs

source .env 2>/dev/null || true

BACKUP_DIR="./backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

# Backup database table
echo "Backing up workflow_status table..."
pg_dump "$DB_URL" -t workflow_status > "$BACKUP_DIR/workflow_status_$TIMESTAMP.sql"

# Backup logs
if [ -d "logs" ] && [ "$(ls -A logs 2>/dev/null)" ]; then
    echo "Backing up logs..."
    tar -czf "$BACKUP_DIR/logs_$TIMESTAMP.tar.gz" logs/
else
    echo "No logs to backup"
fi

echo "Backup completed: $TIMESTAMP"
echo "Files created:"
ls -la "$BACKUP_DIR/"*"$TIMESTAMP"*
