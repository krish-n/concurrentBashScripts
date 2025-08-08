#!/bin/bash
# Simple monitoring script for PostgreSQL-based workflows

source .env 2>/dev/null || true

echo "Starting live monitoring (press Ctrl+C to exit)..."
watch -n ${CHECK_INTERVAL:-5} './main_orchestrator.sh status'
