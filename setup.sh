#!/bin/bash

# Setup script for PostgreSQL-based workflow orchestration system
# This script sets up the environment and makes scripts executable

set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

log "${BLUE}Setting up PostgreSQL-based Workflow Orchestration System...${NC}"

# Create necessary directories
log "Creating directories..."
mkdir -p logs
mkdir -p backups

# Check for required dependencies
log "Checking dependencies..."

# Check if PostgreSQL client is installed
if ! command -v psql &> /dev/null; then
    log "${RED}ERROR: PostgreSQL client (psql) is not installed${NC}"
    log "Please install PostgreSQL client:"
    log "  - Ubuntu/Debian: ${YELLOW}sudo apt-get install postgresql-client${NC}"
    log "  - RHEL/CentOS: ${YELLOW}sudo yum install postgresql${NC}"
    log "  - macOS: ${YELLOW}brew install postgresql${NC}"
    exit 1
fi

# Check if curl is installed
if ! command -v curl &> /dev/null; then
    log "${RED}ERROR: curl is not installed${NC}"
    log "Please install curl:"
    log "  - Ubuntu/Debian: ${YELLOW}sudo apt-get install curl${NC}"
    log "  - RHEL/CentOS: ${YELLOW}sudo yum install curl${NC}"
    log "  - macOS: curl is usually pre-installed"
    exit 1
fi

# Database configuration
DB_HOST="aws-0-ap-southeast-1.pooler.supabase.com"
DB_PORT="6543"
DB_NAME="postgres"
DB_USER="postgres.lmirklltodkwazqkryno"
DB_PASS="zFVsErhHOhpmUIXw"
DB_SSL="require"
DB_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=${DB_SSL}"

# Test database connection
log "Testing database connection..."
if psql "$DB_URL" -c "SELECT NOW() as current_time;" >/dev/null 2>&1; then
    log "${GREEN}Database connection successful${NC}"
else
    log "${RED}ERROR: Cannot connect to PostgreSQL database${NC}"
    log "Please check:"
    log "  - Network connectivity to Supabase"
    log "  - Database credentials"
    log "  - SSL configuration"
    exit 1
fi

# Make scripts executable
log "Making scripts executable..."
chmod +x main_orchestrator.sh 2>/dev/null || log "${YELLOW}main_orchestrator.sh not found - please ensure it's in the current directory${NC}"
chmod +x workflow1.sh 2>/dev/null || log "${YELLOW}workflow1.sh not found - please ensure it's in the current directory${NC}"
chmod +x workflow2.sh 2>/dev/null || log "${YELLOW}workflow2.sh not found - please ensure it's in the current directory${NC}"

# Initialize database
log "Initializing database..."

psql "$DB_URL" <<EOF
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
);

-- Initialize workflow entries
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
    error_message = NULL;
EOF

log "${GREEN}Database initialized successfully${NC}"

# Create environment configuration file
log "Creating environment configuration..."
cat > .env << EOF
# PostgreSQL Workflow Orchestration Environment Configuration

# Database configuration
DB_HOST=aws-0-ap-southeast-1.pooler.supabase.com
DB_PORT=6543
DB_NAME=postgres
DB_USER=postgres.lmirklltodkwazqkryno
DB_PASS=zFVsErhHOhpmUIXw
DB_SSL=require

# Logging configuration
LOG_DIR=./logs

# API configuration (customize these for your actual endpoints)
API_BASE_URL=https://api.example.com/v1
API_TOKEN=YOUR_TOKEN_HERE
API_CLIENT_ID=your_client_id

# Monitoring configuration
CHECK_INTERVAL=5
MAX_RETRIES=3

# Process configuration
WORKFLOW1_SCRIPT=./workflow1.sh
WORKFLOW2_SCRIPT=./workflow2.sh
EOF

log "${GREEN}Environment configuration created (.env)${NC}"

# Create a simple monitoring script
log "Creating monitoring helper script..."
cat > monitor.sh << 'EOF'
#!/bin/bash
# Simple monitoring script for PostgreSQL-based workflows

source .env 2>/dev/null || true

echo "Starting live monitoring (press Ctrl+C to exit)..."
watch -n ${CHECK_INTERVAL:-5} './main_orchestrator.sh status'
EOF

chmod +x monitor.sh

log "${GREEN}Monitoring script created (monitor.sh)${NC}"

# Create backup script
log "Creating backup script..."
cat > backup.sh << 'EOF'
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
EOF

chmod +x backup.sh

log "${GREEN}Backup script created (backup.sh)${NC}"

# Create database query helper script
log "Creating database query helper script..."
cat > db_query.sh << 'EOF'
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
EOF

chmod +x db_query.sh

log "${GREEN}Database query helper script created (db_query.sh)${NC}"

# Create a simple test script
log "Creating test script..."
cat > test_workflows.sh << 'EOF'
#!/bin/bash
# Test script to verify workflow system

echo "=== Testing Workflow Orchestration System ==="

echo "1. Testing database connection..."
if ./main_orchestrator.sh test-db; then
    echo "✓ Database connection OK"
else
    echo "✗ Database connection FAILED"
    exit 1
fi

echo ""
echo "2. Testing workflow scripts..."
if [ -x "./workflow1.sh" ] && [ -x "./workflow2.sh" ]; then
    echo "✓ Workflow scripts are executable"
else
    echo "✗ Workflow scripts are not executable"
    exit 1
fi

echo ""
echo "3. Initializing database..."
if ./main_orchestrator.sh init; then
    echo "✓ Database initialized successfully"
else
    echo "✗ Database initialization FAILED"
    exit 1
fi

echo ""
echo "4. Checking initial status..."
./main_orchestrator.sh status

echo ""
echo "=== Test completed successfully! ==="
echo "You can now start the workflows with: ./main_orchestrator.sh start"
EOF

chmod +x test_workflows.sh

log "${GREEN}Test script created (test_workflows.sh)${NC}"

# Display usage instructions
log "${GREEN}Setup completed successfully!${NC}"
log ""
log "${BLUE}=== IMPORTANT: API Configuration ===${NC}"
log "${YELLOW}The workflow scripts currently use httpbin.org for testing.${NC}"
log "${YELLOW}Replace the API endpoints in workflow1.sh and workflow2.sh with your actual API endpoints.${NC}"
log ""
log "${BLUE}=== Usage Instructions ===${NC}"
log "1. Test the system: ${YELLOW}./test_workflows.sh${NC}"
log "2. Start the workflows: ${YELLOW}./main_orchestrator.sh start${NC}"
log "3. Monitor progress: ${YELLOW}./main_orchestrator.sh status${NC}"
log ""
log "${BLUE}=== Available Commands ===${NC}"
log "   ${YELLOW}./main_orchestrator.sh start${NC}    - Start both workflows"
log "   ${YELLOW}./main_orchestrator.sh status${NC}   - Check status"
log "   ${YELLOW}./main_orchestrator.sh stop${NC}     - Stop all workflows"
log "   ${YELLOW}./main_orchestrator.sh test-db${NC}  - Test database connection"
log "   ${YELLOW}./monitor.sh${NC}                    - Live monitoring"
log "   ${YELLOW}./db_query.sh status${NC}            - Database query helper"
log "   ${YELLOW}./backup.sh${NC}                     - Backup database and logs"
log "   ${YELLOW}./test_workflows.sh${NC}             - Run system tests"
log ""
log "${BLUE}=== Directory Structure ===${NC}"
log "   logs/                  - Log files"
log "   backups/               - Backup files"
log "   .env                   - Environment configuration"
log "   *.sh                   - Executable scripts"
log ""
log "${BLUE}=== Database Details ===${NC}"
log "   Host: ${DB_HOST}"
log "   Database: ${DB_NAME}"
log "   Table: workflow_status"
log ""
log "${GREEN}Ready to start! Run './test_workflows.sh' to verify everything works.${NC}"