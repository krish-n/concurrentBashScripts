#!/bin/bash
# Database query helper script

source .env 2>/dev/null || true

DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

case "${1:-help}" in
    "status")
        echo "=== Current Workflow Status ==="
        psql "$DB_URL" -c "
        SELECT 
            process_name,
            status,
            progress || '%' as progress,
            to_char(start_time, 'YYYY-MM-DD HH24:MI:SS') as started,
            to_char(end_time, 'YYYY-MM-DD HH24:MI:SS') as ended,
            to_char(last_updated, 'YYYY-MM-DD HH24:MI:SS') as last_updated,
            error_message
        FROM workflow_status 
        ORDER BY process_name;
        "
        ;;
    "history")
        echo "=== Workflow History (Last 10 records) ==="
        psql "$DB_URL" -c "
        SELECT 
            process_name,
            status,
            progress || '%' as progress,
            to_char(start_time, 'MM-DD HH24:MI') as started,
            to_char(end_time, 'MM-DD HH24:MI') as ended,
            CASE 
                WHEN error_message IS NOT NULL THEN substring(error_message, 1, 30) || '...'
                ELSE 'OK'
            END as result
        FROM workflow_status 
        ORDER BY last_updated DESC 
        LIMIT 10;
        "
        ;;
    "reset")
        echo "=== Resetting Workflow Status ==="
        psql "$DB_URL" -c "
        UPDATE workflow_status 
        SET status = 'STOPPED', 
            progress = 0, 
            end_time = NULL, 
            error_message = NULL,
            last_updated = NOW()
        WHERE process_name IN ('workflow1', 'workflow2');
        "
        echo "Workflow status reset to STOPPED"
        ;;
    "clean")
        echo "=== Cleaning Old Records (keeping last 100) ==="
        # Note: This assumes you might have historical records
        # Modify according to your actual table structure
        echo "No cleanup implemented for current table structure"
        ;;
    *)
        echo "Database Query Helper"
        echo "Usage: $0 {status|history|reset|clean}"
        echo "  status  - Show current workflow status"
        echo "  history - Show recent workflow history"
        echo "  reset   - Reset all workflows to STOPPED"
        echo "  clean   - Clean old records (if applicable)"
        ;;
esac
