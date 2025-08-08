#!/bin/bash

# Main orchestrator script
# This script manages two concurrent workflow processes with PostgreSQL DB tracking

set -euo pipefail

# Configuration
DB_HOST="${DB_HOST:-aws-0-ap-southeast-1.pooler.supabase.com}"
DB_PORT="${DB_PORT:-6543}"
DB_NAME="${DB_NAME:-postgres}"
DB_USER="${DB_USER:-postgres.lmirklltodkwazqkryno}"
DB_PASS="${DB_PASS:-zFVsErhHOhpmUIXw}"
DB_SSL="${DB_SSL:-require}"

LOG_DIR="${LOG_DIR:-./logs}"
WORKFLOW1_SCRIPT="./workflow1.sh"
WORKFLOW2_SCRIPT="./workflow2.sh"
CHECK_INTERVAL=5  # seconds

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Database connection string
DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

# Logging function
log() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Execute PostgreSQL command
execute_sql() {
    local sql="$1"
    psql "$DB_URL" -c "$sql" -t -A 2>/dev/null
}

# Execute PostgreSQL command and return result
query_sql() {
    local sql="$1"
    psql "$DB_URL" -c "$sql" -t -A 2>/dev/null | head -1
}

# Initialize database
init_db() {
    log "${BLUE}Initializing PostgreSQL database...${NC}"
    
    # Check connection
    if ! psql "$DB_URL" -c "SELECT 1;" >/dev/null 2>&1; then
        log "${RED}ERROR: Cannot connect to PostgreSQL database${NC}"
        log "Please check your database credentials and network connectivity"
        exit 1
    fi
    
    execute_sql "
    CREATE TABLE IF NOT EXISTS workflow_status (
        id SERIAL PRIMARY KEY,
        process_name VARCHAR(50) UNIQUE NOT NULL,
        status VARCHAR(20) NOT NULL CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED', 'STOPPED')),
        pid INTEGER,
        start_time TIMESTAMP WITH TIME ZONE,
        end_time TIMESTAMP WITH TIME ZONE,
        progress INTEGER DEFAULT 0,
        last_updated TIMESTAMP WITH TIME ZONE,
        error_message TEXT
    );"
    
    execute_sql "
    INSERT INTO workflow_status (process_name, status, start_time, last_updated) 
    VALUES 
    ('workflow1', 'STOPPED', NOW(), NOW()),
    ('workflow2', 'STOPPED', NOW(), NOW())
    ON CONFLICT (process_name) 
    DO UPDATE SET 
        status = EXCLUDED.status,
        start_time = EXCLUDED.start_time,
        last_updated = EXCLUDED.last_updated,
        end_time = NULL,
        progress = 0,
        error_message = NULL;"
    
    log "${GREEN}Database initialized successfully${NC}"
}

# Update process status in DB
update_status() {
    local process_name="$1"
    local status="$2"
    local pid="${3:-NULL}"
    local progress="${4:-0}"
    local error_msg="${5:-}"
    
    local sql="UPDATE workflow_status 
               SET status = '$status',
                   pid = ${pid},
                   progress = $progress,
                   last_updated = NOW()"
    
    if [[ "$status" == "COMPLETED" || "$status" == "FAILED" ]]; then
        sql="$sql, end_time = NOW()"
    fi
    
    if [[ -n "$error_msg" ]]; then
        sql="$sql, error_message = '$error_msg'"
    else
        sql="$sql, error_message = NULL"
    fi
    
    sql="$sql WHERE process_name = '$process_name';"
    
    execute_sql "$sql"
}

# Get process status from DB
get_status() {
    local process_name="$1"
    query_sql "SELECT status FROM workflow_status WHERE process_name = '$process_name';"
}

# Get process PID from DB
get_pid() {
    local process_name="$1"
    local result=$(query_sql "SELECT pid FROM workflow_status WHERE process_name = '$process_name';")
    echo "${result:-NULL}"
}

# Check if process is actually running
is_process_running() {
    local pid="$1"
    if [[ -n "$pid" && "$pid" != "NULL" && "$pid" -gt 0 ]]; then
        kill -0 "$pid" 2>/dev/null
    else
        return 1
    fi
}

# Start a workflow process
start_workflow() {
    local process_name="$1"
    local script_path="$2"
    
    log "${BLUE}Starting $process_name...${NC}"
    
    # Create log directory if it doesn't exist
    mkdir -p "$LOG_DIR"
    
    # Start the workflow in background
    nohup "$script_path" "$process_name" > "$LOG_DIR/${process_name}.log" 2>&1 &
    local pid=$!
    
    # Update DB with running status and PID
    update_status "$process_name" "RUNNING" "$pid" 0
    
    log "${GREEN}$process_name started with PID $pid${NC}"
}

# Monitor processes
monitor_processes() {
    log "${BLUE}Monitoring processes...${NC}"
    
    while true; do
        local all_completed=true
        
        for process in "workflow1" "workflow2"; do
            local status=$(get_status "$process")
            local pid=$(get_pid "$process")
            
            case "$status" in
                "RUNNING")
                    if ! is_process_running "$pid"; then
                        # Process died unexpectedly
                        update_status "$process" "FAILED" "NULL" 0 "Process died unexpectedly"
                        log "${RED}$process (PID: $pid) has died unexpectedly${NC}"
                    else
                        all_completed=false
                        # Get current progress
                        local progress=$(query_sql "SELECT progress FROM workflow_status WHERE process_name = '$process';")
                        log "${YELLOW}$process is running (PID: $pid, Progress: ${progress:-0}%)${NC}"
                    fi
                    ;;
                "COMPLETED")
                    log "${GREEN}$process has completed successfully${NC}"
                    ;;
                "FAILED")
                    local error_msg=$(query_sql "SELECT error_message FROM workflow_status WHERE process_name = '$process';")
                    log "${RED}$process has failed: ${error_msg:-Unknown error}${NC}"
                    ;;
                "STOPPED")
                    all_completed=false
                    ;;
            esac
        done
        
        if $all_completed; then
            log "${GREEN}All workflows have completed${NC}"
            break
        fi
        
        sleep $CHECK_INTERVAL
    done
}

# Display status
show_status() {
    log "${BLUE}Current Status:${NC}"
    psql "$DB_URL" -c "
    SELECT 
        process_name as \"Process\",
        status as \"Status\", 
        pid as \"PID\",
        progress || '%' as \"Progress\",
        to_char(start_time, 'YYYY-MM-DD HH24:MI:SS') as \"Started\",
        to_char(last_updated, 'YYYY-MM-DD HH24:MI:SS') as \"Last Updated\",
        CASE 
            WHEN error_message IS NOT NULL THEN substring(error_message, 1, 50) || '...'
            ELSE ''
        END as \"Error\"
    FROM workflow_status 
    ORDER BY process_name;
    "
}

# Stop processes
stop_processes() {
    log "${YELLOW}Stopping all processes...${NC}"
    
    for process in "workflow1" "workflow2"; do
        local status=$(get_status "$process")
        local pid=$(get_pid "$process")
        
        if [[ "$status" == "RUNNING" && -n "$pid" && "$pid" != "NULL" && "$pid" -gt 0 ]]; then
            log "${YELLOW}Stopping $process (PID: $pid)...${NC}"
            
            # Try graceful shutdown first
            kill -TERM "$pid" 2>/dev/null || true
            sleep 2
            
            # Force kill if still running
            if is_process_running "$pid"; then
                kill -KILL "$pid" 2>/dev/null || true
            fi
            
            update_status "$process" "STOPPED" "NULL" 0
            log "${GREEN}$process stopped${NC}"
        fi
    done
}

# Cleanup function
cleanup() {
    log "${YELLOW}Cleaning up...${NC}"
    stop_processes
    exit 0
}

# Set up signal handlers
trap cleanup SIGINT SIGTERM

# Check PostgreSQL client installation
check_psql() {
    if ! command -v psql &> /dev/null; then
        log "${RED}ERROR: PostgreSQL client (psql) is not installed${NC}"
        log "Please install PostgreSQL client:"
        log "  - Ubuntu/Debian: sudo apt-get install postgresql-client"
        log "  - RHEL/CentOS: sudo yum install postgresql"
        log "  - macOS: brew install postgresql"
        exit 1
    fi
}

# Main function
main() {
    check_psql
    
    case "${1:-start}" in
        "start")
            init_db
            
            # Check if workflows are already running
            for process in "workflow1" "workflow2"; do
                local status=$(get_status "$process")
                local pid=$(get_pid "$process")
                
                if [[ "$status" == "RUNNING" && -n "$pid" && "$pid" != "NULL" && "$pid" -gt 0 ]]; then
                    if is_process_running "$pid"; then
                        log "${YELLOW}$process is already running (PID: $pid)${NC}"
                        continue
                    else
                        # Process is marked as running but not actually running
                        update_status "$process" "STOPPED" "NULL" 0
                    fi
                fi
                
                # Start the workflow
                if [[ "$process" == "workflow1" ]]; then
                    start_workflow "$process" "$WORKFLOW1_SCRIPT"
                else
                    start_workflow "$process" "$WORKFLOW2_SCRIPT"
                fi
            done
            
            monitor_processes
            ;;
        "status")
            show_status
            ;;
        "stop")
            stop_processes
            ;;
        "init")
            init_db
            ;;
        "test-db")
            log "${BLUE}Testing database connection...${NC}"
            if psql "$DB_URL" -c "SELECT NOW() as current_time;" 2>/dev/null; then
                log "${GREEN}Database connection successful${NC}"
            else
                log "${RED}Database connection failed${NC}"
                exit 1
            fi
            ;;
        *)
            echo "Usage: $0 {start|status|stop|init|test-db}"
            echo "  start   - Initialize DB and start workflows"
            echo "  status  - Show current status"
            echo "  stop    - Stop all running workflows"
            echo "  init    - Initialize/reset database only"
            echo "  test-db - Test database connection"
            exit 1
            ;;
    esac
}

main "$@"