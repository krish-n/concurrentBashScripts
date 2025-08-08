#!/bin/bash

# Workflow 2 - API orchestration script
# This script handles a different series of API calls and tracks progress in PostgreSQL

set -euo pipefail

PROCESS_NAME="${1:-workflow2}"

# Database configuration
DB_HOST="${DB_HOST:-aws-0-ap-southeast-1.pooler.supabase.com}"
DB_PORT="${DB_PORT:-6543}"
DB_NAME="${DB_NAME:-postgres}"
DB_USER="${DB_USER:-postgres.lmirklltodkwazqkryno}"
DB_PASS="${DB_PASS:-zFVsErhHOhpmUIXw}"
DB_SSL="${DB_SSL:-require}"

# Database connection string
DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

LOG_PREFIX="[WORKFLOW2]"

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
step1_setup() {
    log "Step 1: Setting up workflow environment"
    update_progress 15
    
    # Simulate setup API call
    if make_api_call "https://httpbin.org/post" "POST" '{"workflow":"workflow2","mode":"production","action":"setup"}'; then
        log "Workflow environment setup successful"
        sleep 2  # Simulate processing time
        update_progress 25
        return 0
    else
        update_status "FAILED" 15 "Failed to setup workflow environment"
        return 1
    fi
}

step2_validate() {
    log "Step 2: Validating system prerequisites"
    update_progress 30
    
    # Simulate validation checks
    for check in "connectivity" "permissions" "resources"; do
        log "Validating $check..."
        if make_api_call "https://httpbin.org/get?validate=$check&workflow=workflow2"; then
            sleep 1
        else
            update_status "FAILED" 30 "Validation failed for $check"
            return 1
        fi
    done
    
    update_progress 45
    log "All validations passed"
    return 0
}

step3_sync_data() {
    log "Step 3: Synchronizing data with external systems"
    update_progress 50
    
    # Simulate data synchronization
    local systems=("system_a" "system_b" "system_c" "system_d")
    local progress_per_system=8
    
    for i in "${!systems[@]}"; do
        local system="${systems[$i]}"
        log "Syncing with $system..."
        
        if make_api_call "https://httpbin.org/post" "POST" "{\"full_sync\":true,\"system\":\"$system\",\"workflow\":\"workflow2\"}"; then
            local current_progress=$((50 + (i + 1) * progress_per_system))
            update_progress $current_progress
            sleep 2
        else
            update_status "FAILED" $((50 + i * progress_per_system)) "Failed to sync with $system"
            return 1
        fi
    done
    
    log "Data synchronization completed"
    return 0
}

step4_execute_operations() {
    log "Step 4: Executing batch operations"
    update_progress 85
    
    # Simulate batch operations
    if make_api_call "https://httpbin.org/post" "POST" '{"operations":["op1","op2","op3"],"workflow":"workflow2","action":"batch_execute"}'; then
        log "Batch operations initiated"
        sleep 4  # Simulate longer processing time
        update_progress 95
        return 0
    else
        update_status "FAILED" 85 "Batch operations failed"
        return 1
    fi
}

step5_cleanup() {
    log "Step 5: Cleaning up and generating reports"
    update_progress 98
    
    # Simulate cleanup and reporting
    if make_api_call "https://httpbin.org/post" "POST" '{"generate_report":true,"workflow":"workflow2","action":"cleanup"}'; then
        log "Cleanup and reporting completed"
        sleep 1
        update_progress 100
        return 0
    else
        update_status "FAILED" 98 "Failed to cleanup and generate reports"
        return 1
    fi
}

# Main workflow execution
main() {
    log "Starting Workflow 2 execution"
    update_status "RUNNING" 0
    
    # Execute workflow steps
    if step1_setup && \
       step2_validate && \
       step3_sync_data && \
       step4_execute_operations && \
       step5_cleanup; then
        
        log "Workflow 2 completed successfully"
        update_status "COMPLETED" 100
    else
        log "Workflow 2 failed"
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