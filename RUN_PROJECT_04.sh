#!/usr/bin/env bash
# ==============================================================================
# PROJECT 04 - AIDDISTRIB - DECENTRALIZED AID DISTRIBUTION DAPP
# Auto-Run Script (Bash - macOS / Linux)
# Double-click or run: ./RUN_PROJECT_04.sh
# Prerequisites: Ganache running on http://127.0.0.1:7545
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# --- Colors ---
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo ""
echo "================================================" -e
echo "  PROJECT 04 - AIDDISTRIB DAPP" -e
echo "================================================" -e
echo ""

# --- Find Python ---
PYTHON_CMD=""
if command -v python3 &>/dev/null; then
    PYTHON_CMD="python3"
elif command -v python &>/dev/null; then
    PYTHON_CMD="python"
else
    echo -e "${RED}[X] Python not found. Install Python 3.10+ from https://python.org${NC}" >&2
    read -p "Press Enter to exit"
    exit 1
fi
echo -e "${GREEN}[OK] Python: $PYTHON_CMD${NC}"
$PYTHON_CMD --version

# --- Install backend dependencies ---
echo -e "${YELLOW}[*] Installing Python dependencies...${NC}"
$PYTHON_CMD -m pip install -r backend/requirements.txt 2>&1 | tail -5
if [ $? -eq 0 ]; then
    echo -e "${GREEN}[OK] Dependencies installed${NC}"
else
    echo -e "${YELLOW}[!] Some dependencies may have failed (continuing anyway)${NC}"
fi

# --- Check .env ---
if [ ! -f "backend/.env" ]; then
    echo -e "${YELLOW}[*] Copying .env.example to .env...${NC}"
    cp backend/.env.example backend/.env
    echo -e "${YELLOW}[!] Please edit backend/.env with your contract address and admin private key${NC}"
fi

# --- Launch backend API ---
echo -e "${YELLOW}[*] Starting API server on http://127.0.0.1:5001...${NC}"
$PYTHON_CMD app.py &
BACKEND_PID=$!

sleep 2
if curl -s http://127.0.0.1:5001 >/dev/null 2>&1; then
    echo -e "${GREEN}[OK] AidDistrib API is ready at http://127.0.0.1:5001${NC}"
else
    echo -e "${YELLOW}[!] API server may still be starting${NC}"
fi

# --- Launch frontend ---
echo -e "${YELLOW}[*] Starting frontend on http://localhost:8080...${NC}"
$PYTHON_CMD -m http.server 8080 &
FRONTEND_PID=$!

sleep 2
if curl -s http://localhost:8080 >/dev/null 2>&1; then
    echo -e "${GREEN}[OK] Frontend is ready at http://localhost:8080${NC}"
    open http://localhost:8080 2>/dev/null || xdg-open http://localhost:8080 2>/dev/null || true
else
    echo -e "${YELLOW}[!] Frontend may still be starting${NC}"
fi

echo ""
echo "================================================" -e
echo "  PROJECT 04 IS RUNNING!" -e
echo "  Frontend: http://localhost:8080" -e
echo "  API:      http://127.0.0.1:5001" -e
echo "================================================" -e
echo ""
echo "  NOTE: Make sure Ganache is running on http://127.0.0.1:7545" -e
echo "        and the smart contract is deployed before using the app." -e
echo ""
echo "  Keep this window open. Press Ctrl+C to stop." -e
echo ""

trap 'echo ""; echo "Stopping servers..."; kill $BACKEND_PID $FRONTEND_PID 2>/dev/null; echo "Servers stopped."; exit' INT TERM
wait