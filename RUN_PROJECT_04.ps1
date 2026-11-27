# ==============================================================================
# PROJECT 04 - AIDDISTRIB - DECENTRALIZED AID DISTRIBUTION DAPP
# Auto-Run Script (PowerShell)
# Double-click RUN_PROJECT_04.bat to launch
#
# Prerequisites: Ganache running on http://127.0.0.1:7545
#                Smart contract deployed via Truffle
# ==============================================================================

$ErrorActionPreference = 'Continue'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
cd $scriptDir

# --- Find Python ---
function Find-Python {
    if (Get-Command python -ErrorAction SilentlyContinue) {
        return (Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source)
    }
    $paths = @(
        "C:\Users\Jfx\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe",
        "C:\Program Files\Python312\python.exe",
        "C:\Program Files\Python311\python.exe",
        "C:\Program Files\Python310\python.exe"
    )
    foreach ($p in $paths) { if (Test-Path $p) { return $p } }
    return $null
}

$pythonPath = Find-Python
if (-not $pythonPath) {
    Write-Host "  [X] Python not found. Install Python 3.10+ from https://python.org" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit 1
}
Write-Host "  [OK] Python: $pythonPath" -ForegroundColor Green
& $pythonPath --version 2>&1 | ForEach-Object { Write-Host "         $_" -ForegroundColor Gray }

# --- Install backend dependencies ---
Write-Host "  [*] Installing Python dependencies..." -ForegroundColor Yellow
& $pythonPath -m pip install -r backend/requirements.txt 2>&1 | Out-Null
if ($LASTEXITCODE -eq 0) {
    Write-Host "  [OK] Dependencies installed" -ForegroundColor Green
} else {
    Write-Host "  [!] Some dependencies may have failed (continuing anyway)" -ForegroundColor Yellow
}

# --- Check .env ---
if (-not (Test-Path "backend/.env")) {
    Write-Host "  [*] Copying .env.example to .env..." -ForegroundColor Yellow
    Copy-Item "backend/.env.example" "backend/.env"
    Write-Host "  [!] Please edit backend/.env with your contract address and admin private key" -ForegroundColor Yellow
}

# --- Launch backend API ---
Write-Host "  [*] Starting API server on http://127.0.0.1:5001..." -ForegroundColor Yellow
$procApi = Start-Process -FilePath $pythonPath -ArgumentList "app.py" -WorkingDirectory "$scriptDir/backend" -WindowStyle Hidden -PassThru

$start = Get-Date
$readyApi = $false
while ((Get-Date) -lt $start.AddSeconds(30)) {
    try { $s = New-Object System.Net.Sockets.TcpClient('127.0.0.1', 5001); $s.Close(); $readyApi = $true; break } catch { Start-Sleep -Milliseconds 500 }
}
if ($readyApi) {
    Write-Host "  [OK] AidDistrib API is ready at http://127.0.0.1:5001" -ForegroundColor Green
} else {
    Write-Host "  [!] API server may still be starting" -ForegroundColor Yellow
}

# --- Launch frontend ---
Write-Host "  [*] Starting frontend on http://localhost:8080..." -ForegroundColor Yellow
$procWeb = Start-Process -FilePath $pythonPath -ArgumentList "-m", "http.server", "8080" -WorkingDirectory "$scriptDir/frontend" -WindowStyle Hidden -PassThru

$start = Get-Date
$readyWeb = $false
while ((Get-Date) -lt $start.AddSeconds(15)) {
    try { $s = New-Object System.Net.Sockets.TcpClient('127.0.0.1', 8080); $s.Close(); $readyWeb = $true; break } catch { Start-Sleep -Milliseconds 500 }
}
if ($readyWeb) {
    Write-Host "  [OK] Frontend is ready at http://localhost:8080" -ForegroundColor Green
    Start-Process "http://localhost:8080"
} else {
    Write-Host "  [!] Frontend may still be starting" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "================================================" -ForegroundColor Green
Write-Host "  PROJECT 04 IS RUNNING!" -ForegroundColor Green
Write-Host "  Frontend: http://localhost:8080" -ForegroundColor Green
Write-Host "  API:      http://127.0.0.1:5001" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  NOTE: Make sure Ganache is running on http://127.0.0.1:7545" -ForegroundColor Yellow
Write-Host "        and the smart contract is deployed before using the app." -ForegroundColor Yellow
Write-Host ""
Write-Host "  Keep this window open. Press Ctrl+C to stop." -ForegroundColor Yellow
Write-Host ""

try { while ($true) { Start-Sleep -Seconds 5 } } catch {
    try { $procApi.Kill() } catch {}
    try { $procWeb.Kill() } catch {}
    Write-Host "Servers stopped." -ForegroundColor Green
}