#!/bin/bash

# Workflow 1 - API orchestration script
# This script handles a series of API calls and tracks progress in PostgreSQL

set -euo pipefail

PROCESS_NAME="${1:-workflow1}"

# Database configuration
DB_HOST="${DB_HOST:-aws-0-ap-southeast-1.pooler.supabase.com}"
DB_PORT="${DB_PORT:-6543}"
DB_NAME="${DB_NAME:-postgres}"
DB_USER="${DB_USER:-postgres.lmirklltodkwazqkryno}"
DB_PASS="${DB_PASS:-zFVsErhHOhpmUIXw}"
DB_SSL="${DB_SSL:-require}"

# Database connection string
DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

LOG_PREFIX="[WORKFLOW1]"

# Logging function
log() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $LOG_PREFIX $1"
}

# Execute PostgreSQL command
execute_sql() {
    local sql="$1"
    psql "$DB_URL" -c "$sql" -t -A 2>/dev/null
}

# Update progress in database
update_progress() {
    local progress="$1"
    local error_msg="${2:-}"
    
    local sql="UPDATE workflow_status 
               SET progress = $progress,
                   last_updated = NOW()"
    
    if [[ -n "$error_msg" ]]; then
        sql="$sql, error_message = '$error_msg'"
    fi
    
    sql="$sql WHERE process_name = '$PROCESS_NAME';"
    
    execute_sql "$sql"
}

# Update status in database
update_status() {
    local status="$1"
    local progress="${2:-0}"
    local error_msg="${3:-}"
    
    local sql="UPDATE workflow_status 
               SET status = '$status',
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
    
    sql="$sql WHERE process_name = '$PROCESS_NAME';"
    
    execute_sql "$sql"
}

# Make API call with retry logic
make_api_call() {
    local endpoint="$1"
    local method="${2:-GET}"
    local data="${3:-}"
    local max_retries=3
    local retry_count=0
    
    while [ $retry_count -lt $max_retries ]; do
        log "Making $method request to $endpoint (attempt $((retry_count + 1))/$max_retries)"
        
        # Simulate API call with curl (replace with actual API endpoints)
        local response
        if [[ -n "$data" ]]; then
            response=$(curl -s -w "%{http_code}" -X "$method" \
                -H "Content-Type: application/json" \
                -H "Authorization: Bearer YOUR_TOKEN_HERE" \
                -d "$data" \
                "$endpoint" 2>/dev/null || echo "000")
        else
            response=$(curl -s -w "%{http_code}" -X "$method" \
                -H "Authorization: Bearer YOUR_TOKEN_HERE" \
                "$endpoint" 2>/dev/null || echo "000")
        fi
        
        local http_code="${response: -3}"
        local response_body="${response%???}"
        
        if [[ "$http_code" =~ ^2[0-9][0-9]$ ]]; then
            log "API call successful (HTTP $http_code): ${response_body:0:100}..."
            return 0
        fi
        
        log "API call failed (HTTP $http_code)"
        retry_count=$((retry_count + 1))
        if [ $retry_count -lt $max_retries ]; then
            local wait_time=$((retry_count * 2))
            log "Retrying in ${wait_time}s..."
            sleep $wait_time
        fi
    done
    
    log "ERROR: API call failed after $max_retries attempts"
    return 1
}

# Workflow steps
step1_initialize() {
    log "Step 1: Initializing workflow"
    update_progress 10
    
    # Simulate initialization API call
    if make_api_call "https://httpbin.org/post" "POST" '{"workflow":"workflow1","action":"initialize"}'; then
        log "Workflow initialization successful"
        sleep 2  # Simulate processing time
        update_progress 20
        return 0
    else
        update_status "FAILED" 10 "Failed to initialize workflow"
        return 1
    fi
}

step2_authenticate() {
    log "Step 2: Authenticating with third-party system"
    update_progress 25
    
    # Simulate authentication API call
    if make_api_call "https://httpbin.org/post" "POST" '{"client_id":"workflow1_client","action":"authenticate"}'; then
        log "Authentication successful"
        sleep 1
        update_progress 35
        return 0
    else
        update_status "FAILED" 25 "Authentication failed"
        return 1
    fi
}

step3_fetch_data() {
    log "Step 3: Fetching required data"
    update_progress 40
    
    # Simulate data fetching
    for i in {1..3}; do
        log "Fetching data batch $i/3"
        if make_api_call "https://httpbin.org/get?batch=$i&workflow=workflow1"; then
            local progress=$((40 + i * 10))
            update_progress $progress
            sleep 2
        else
            update_status "FAILED" $((40 + (i-1) * 10)) "Failed to fetch data batch $i"
            return 1
        fi
    done
    
    log "Data fetching completed"
    return 0
}

step4_process_data() {
    log "Step 4: Processing data"
    update_progress 75
    
    # Simulate data processing
    if make_api_call "https://httpbin.org/post" "POST" '{"action":"process_data","workflow":"workflow1"}'; then
        log "Data processing initiated"
        sleep 3  # Simulate processing time
        update_progress 85
        return 0
    else
        update_status "FAILED" 75 "Data processing failed"
        return 1
    fi
}

step5_finalize() {
    log "Step 5: Finalizing workflow"
    update_progress 90
    
    # Simulate finalization API call
    if make_api_call "https://httpbin.org/post" "POST" '{"workflow_id":"workflow1","action":"finalize"}'; then
        log "Workflow finalization successful"
        sleep 1
        update_progress 100
        return 0
    else
        update_status "FAILED" 90 "Failed to finalize workflow"
        return 1
    fi
}

# Main workflow execution
main() {
    log "Starting Workflow 1 execution"
    update_status "RUNNING" 0
    
    # Execute workflow steps
    if step1_initialize && \
       step2_authenticate && \
       step3_fetch_data && \
       step4_process_data && \
       step5_finalize; then
        
        log "Workflow 1 completed successfully"
        update_status "COMPLETED" 100
    else
        log "Workflow 1 failed"
        # Status already updated in the failing step
        exit 1
    fi
}

# Handle signals for graceful shutdown
cleanup() {
    log "Received termination signal, cleaning up..."
    update_status "STOPPED" 0 "Process terminated by signal"
    exit 0
}

trap cleanup SIGTERM SIGINT

# Execute main function
main