# Setup Guide — Project 4 (Decentralized Aid Distribution)

## Prerequisites

- Python 3.8+
- Node.js + Truffle (for smart contract deployment)
- Ganache (local Ethereum blockchain) or access to a testnet
- MetaMask browser extension

## Step 1: Deploy the Smart Contract

```bash
# From the project root
cd 04-decentralized-aid-distribution

# Initialize a Truffle project (if not already done)
truffle init

# Copy the contract into contracts/
# AidDistribution.sol is already in contracts/

# Compile
truffle compile

# Start Ganache (local blockchain on http://127.0.0.1:7545)

# Deploy
truffle migrate --network development

# Note the deployed contract address from the migration output
```

## Step 2: Configure the Backend

```bash
cd backend

# Install dependencies
pip install -r requirements.txt

# Create .env from example
cp .env.example .env

# Edit .env:
#   WEB3_PROVIDER_URI=http://127.0.0.1:7545
#   CONTRACT_ADDRESS=<deployed address from truffle migrate>
#   ADMIN_PRIVATE_KEY=<owner private key from Ganache>
#   PORT=5001

# Run the API
python app.py
# → http://127.0.0.1:5001
```

## Step 3: Serve the Frontend

```bash
cd frontend

# Serve with Python
python -m http.server 8080
# → http://localhost:8080
```

Or open `frontend/index.html` directly in a browser.

## Step 4: Use the DApp

1. Open the frontend in your browser
2. Click **Connect Wallet** and connect MetaMask to your local Ganache network
3. The admin (deployer address) can register beneficiaries and allocate aid
4. Beneficiaries can claim aid using their private key
5. Use **Lookup Records** to view any beneficiary or aid allocation

## Environment Variables (.env)

| Variable | Example | Description |
|----------|---------|-------------|
| `WEB3_PROVIDER_URI` | `http://127.0.0.1:7545` | Ethereum node / Ganache URI |
| `CONTRACT_ADDRESS` | `0x1234...` | Deployed AidDistribution address |
| `ADMIN_PRIVATE_KEY` | `0xabcd...` | Owner/admin private key |
| `SECRET_KEY` | `change-in-production` | Flask secret key |
| `PORT` | `5001` | Backend port |

## Notes

- The frontend uses a simulated wallet connection if no Web3 provider is present; install MetaMask for real blockchain interaction.
- All state changes (registration, allocation, claiming) require signed transactions.
- Claiming aid requires the beneficiary's private key — in production, this would be handled via wallet signing rather than raw key input.
