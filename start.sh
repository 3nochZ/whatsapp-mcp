#!/usr/bin/env bash
set -euo pipefail

mkdir -p /app/whatsapp-bridge/store

cleanup() {
    echo "Shutting down processes..."
    kill "${BRIDGE_PID:-}" "${MCP_PID:-}" 2>/dev/null || true
    wait "${BRIDGE_PID:-}" "${MCP_PID:-}" 2>/dev/null || true
}
trap cleanup SIGTERM SIGINT

echo "Starting whatsapp-bridge..."
(
    cd /app/whatsapp-bridge
    exec ./whatsapp-bridge
) &
BRIDGE_PID=$!

echo "Starting whatsapp-mcp-server (transport=${MCP_TRANSPORT:-sse}, port=${PORT:-8000})..."
(
    cd /app/whatsapp-mcp-server
    exec /app/whatsapp-mcp-server/.venv/bin/python main.py
) &
MCP_PID=$!

# Wait for either process to exit; if one dies, stop the other so Railway restarts cleanly
wait -n "$BRIDGE_PID" "$MCP_PID"
EXIT_CODE=$?
echo "A child process exited with code $EXIT_CODE; stopping remaining process."
cleanup
exit "$EXIT_CODE"
