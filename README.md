# Decentralized Aid Distribution (DApp)

Transparent palliative/government aid distribution on the Ethereum Sepolia testnet. Every registration, allocation and claim is an on-chain transaction anyone can audit.

## Architecture
Browser (HTML/JS) -> Flask API (Web3.py) -> Sepolia smart contract (`contracts/AidDistribution.sol`)

- Admin registers beneficiaries and allocates aid (protected by `ADMIN_API_TOKEN`).
- Beneficiaries claim only their own allocations (enforced by the contract).
- The backend finds or deploys the contract automatically on startup.

## Environment variables
| Name | Purpose |
|------|---------|
| WEB3_PROVIDER_URI | Sepolia RPC URL (free Alchemy/Infura) |
| ADMIN_PRIVATE_KEY | Throwaway testnet wallet funded from a Sepolia faucet |
| ADMIN_API_TOKEN | Secret for admin actions |

## Run locally
```
pip install -r requirements.txt
cd backend && python app.py
```
Open http://127.0.0.1:5001

## Deploy
Render > New > Blueprint (uses `render.yaml`), then fill the three variables.

Use testnet wallets only. Never use a wallet that holds real funds.
