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
