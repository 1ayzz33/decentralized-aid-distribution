# Python backend for the Decentralized Aid Distribution DApp.
# Serves the frontend and a JSON API backed by an Ethereum smart contract.
#
# Environment variables:
#   WEB3_PROVIDER_URI  RPC URL (e.g. Sepolia from Alchemy/Infura)
#   ADMIN_PRIVATE_KEY  Owner wallet private key (throwaway testnet wallet only)
#   ADMIN_API_TOKEN    Secret needed to call admin endpoints
#   CONTRACT_ADDRESS   Optional. If empty, the contract is found or deployed automatically.

import os
import json
import logging
from functools import wraps

import rlp
from flask import Flask, request, jsonify, send_from_directory
from flask_cors import CORS
from web3 import Web3
from eth_utils import keccak, to_checksum_address
from dotenv import load_dotenv

try:  # web3 v7+
    from web3.middleware import ExtraDataToPOAMiddleware as _poa
except ImportError:  # web3 v6
    from web3.middleware import geth_poa_middleware as _poa

load_dotenv()

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
FRONTEND_DIR = os.path.join(os.path.dirname(BASE_DIR), "frontend")

app = Flask(__name__, static_folder=None)
app.secret_key = os.getenv("SECRET_KEY", "dev-secret-key-change-in-production")
CORS(app)

WEB3_PROVIDER_URI = os.getenv("WEB3_PROVIDER_URI", "http://127.0.0.1:7545")
CONTRACT_ADDRESS = os.getenv("CONTRACT_ADDRESS", "")
ADMIN_PRIVATE_KEY = os.getenv("ADMIN_PRIVATE_KEY", "")
ADMIN_API_TOKEN = os.getenv("ADMIN_API_TOKEN", "")

if WEB3_PROVIDER_URI == "tester":  # in-memory chain, used only by automated tests
    from web3 import EthereumTesterProvider
    w3 = Web3(EthereumTesterProvider())
else:
    w3 = Web3(Web3.HTTPProvider(WEB3_PROVIDER_URI))
    try:
        w3.middleware_onion.inject(_poa, layer=0)
    except Exception:
        pass

with open(os.path.join(BASE_DIR, "abi", "AidDistribution.json")) as f:
    _artifact = json.load(f)
CONTRACT_ABI = _artifact["abi"]
CONTRACT_BYTECODE = _artifact["bytecode"]

contract = None
last_error = ""


def _send(tx_fn_or_dict, account):
    tx_params = {
        "chainId": w3.eth.chain_id,
        "from": account.address,
        "gasPrice": w3.eth.gas_price,
        "nonce": w3.eth.get_transaction_count(account.address, "pending"),
    }
    tx = tx_fn_or_dict.build_transaction(tx_params)
    signed = account.sign_transaction(tx)
    raw = getattr(signed, "raw_transaction", None) or signed.rawTransaction
    tx_hash = w3.eth.send_raw_transaction(raw)
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=180)
    if receipt.status != 1:
        raise RuntimeError("Transaction reverted on-chain")
    return tx_hash, receipt


def _create_address(sender, nonce):
    return to_checksum_address(keccak(rlp.encode([bytes.fromhex(sender[2:]), nonce]))[12:])


def init_contract():
    """Use CONTRACT_ADDRESS if set; otherwise find the contract this admin wallet
    already deployed, or deploy a new one. Stateless, so safe on hosts with no disk."""
    global contract
    if not w3.is_connected():
        logger.error("Blockchain RPC not reachable: %s", WEB3_PROVIDER_URI)
        return
    if CONTRACT_ADDRESS:
        contract = w3.eth.contract(address=Web3.to_checksum_address(CONTRACT_ADDRESS), abi=CONTRACT_ABI)
        return
    if not ADMIN_PRIVATE_KEY:
        logger.error("ADMIN_PRIVATE_KEY missing; cannot find or deploy contract")
        return
    admin = w3.eth.account.from_key(ADMIN_PRIVATE_KEY)
    nonce = w3.eth.get_transaction_count(admin.address)
    for n in range(min(nonce, 30)):
        addr = _create_address(admin.address, n)
        if len(w3.eth.get_code(addr)) > 0:
            try:
                c = w3.eth.contract(address=addr, abi=CONTRACT_ABI)
                if c.functions.owner().call() == admin.address:
                    contract = c
                    logger.info("Found existing contract at %s", addr)
                    return
            except Exception:
                continue
    factory = w3.eth.contract(abi=CONTRACT_ABI, bytecode=CONTRACT_BYTECODE)
    _, receipt = _send(factory.constructor(), admin)
    contract = w3.eth.contract(address=receipt.contractAddress, abi=CONTRACT_ABI)
    logger.info("Deployed new contract at %s", receipt.contractAddress)


def require_admin(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        if not ADMIN_API_TOKEN or request.headers.get("X-Admin-Token") != ADMIN_API_TOKEN:
            return jsonify({"error": "Admin token required or incorrect."}), 401
        return fn(*args, **kwargs)
    return wrapper


def try_init():
    global last_error
    try:
        last_error = ""
        init_contract()
        if contract is None and not last_error:
            last_error = "Contract not initialised (check RPC URL and ADMIN_PRIVATE_KEY)."
    except Exception as exc:
        logger.exception("Contract initialisation failed")
        last_error = str(exc)[:300]


try_init()


@app.before_request
def retry_init_if_needed():
    # Self-heal: if start-up failed (e.g. wallet funded later), retry on the next API call.
    if contract is None and request.path.startswith("/api/") and request.path != "/api/diagnose":
        try_init()


@app.route("/api/diagnose")
def diagnose():
    info = {"rpc_reachable": False, "admin_wallet": None, "balance_eth": None,
            "contract": contract.address if contract else None, "last_error": last_error,
            "admin_token_set": bool(ADMIN_API_TOKEN)}
    try:
        info["rpc_reachable"] = w3.is_connected()
        if ADMIN_PRIVATE_KEY:
            acct = w3.eth.account.from_key(ADMIN_PRIVATE_KEY)
            info["admin_wallet"] = acct.address
            info["balance_eth"] = float(w3.from_wei(w3.eth.get_balance(acct.address), "ether"))
    except Exception as exc:
        info["last_error"] = info["last_error"] or str(exc)[:300]
    if not info["rpc_reachable"]:
        info["diagnosis"] = "Cannot reach blockchain: WEB3_PROVIDER_URI is wrong or incomplete."
    elif not ADMIN_PRIVATE_KEY:
        info["diagnosis"] = "ADMIN_PRIVATE_KEY is missing."
    elif info["balance_eth"] == 0:
        info["diagnosis"] = "Admin wallet has 0 Sepolia ETH. Fund it from a faucet; the site retries automatically."
    elif not contract:
        info["diagnosis"] = "Contract not ready. See last_error."
    else:
        info["diagnosis"] = "All good."
    return jsonify(info)


@app.route("/")
def index():
    return send_from_directory(FRONTEND_DIR, "index.html")


@app.route("/<path:path>")
def static_files(path):
    if path.startswith("api/"):
        return jsonify({"error": "Not found"}), 404
    return send_from_directory(FRONTEND_DIR, path)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def get_admin_account():
    if not ADMIN_PRIVATE_KEY:
        raise ValueError("ADMIN_PRIVATE_KEY not configured")
    return w3.eth.account.from_key(ADMIN_PRIVATE_KEY)


def build_and_send_tx(function_call, account):
    tx_hash, receipt = _send(function_call, account)
    return tx_hash.hex(), receipt


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------


@app.route("/api/health", methods=["GET"])
def health():
    return jsonify({
        "status": "ok",
        "connected": w3.is_connected(),
        "contract_address": CONTRACT_ADDRESS,
        "network_id": w3.eth.chain_id if w3.is_connected() else None,
    })


@app.route("/api/contract/info", methods=["GET"])
def contract_info():
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    try:
        owner = contract.functions.owner().call()
        aid_count = contract.functions.getAidCount().call()
        stats = contract.functions.getPlatformStats().call()
        return jsonify({
            "owner": owner,
            "aid_count": aid_count,
            "total_beneficiaries": stats[0],
            "total_aid_allocated": stats[1],
            "total_aid_claimed": stats[2],
            "total_aid_pending": stats[3],
        })
    except Exception as exc:
        logger.exception("contract_info failed")
        return jsonify({"error": str(exc)}), 500


@app.route("/api/beneficiary/<address>", methods=["GET"])
def get_beneficiary(address):
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    try:
        checksum = Web3.to_checksum_address(address)
        data = contract.functions.getBeneficiary(checksum).call()
        aid_ids = contract.functions.getBeneficiaryAidIds(checksum).call()
        return jsonify({
            "addr": data[0],
            "name": data[1],
            "bvn": data[2],
            "phone": data[3],
            "location": data[4],
            "is_registered": data[5],
            "is_active": data[6],
            "registered_at": data[7],
            "aid_ids": [str(aid) for aid in aid_ids],
        })
    except Exception as exc:
        logger.exception("get_beneficiary failed")
        return jsonify({"error": str(exc)}), 400


@app.route("/api/aid/<int:aid_id>", methods=["GET"])
def get_aid_allocation(aid_id):
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    try:
        data = contract.functions.getAidAllocation(aid_id).call()
        return jsonify({
            "id": data[0],
            "beneficiary": data[1],
            "aid_type": data[2],
            "amount": data[3],
            "is_claimed": data[4],
            "allocated_at": data[5],
            "claimed_at": data[6],
        })
    except Exception as exc:
        logger.exception("get_aid_allocation failed")
        return jsonify({"error": str(exc)}), 400


@app.route("/api/admin/register-beneficiary", methods=["POST"])
@require_admin
def register_beneficiary():
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    account = get_admin_account()
    data = request.get_json(force=True) or {}
    beneficiary = data.get("beneficiary_address")
    name = data.get("name", "")
    bvn = data.get("bvn", "")
    phone = data.get("phone", "")
    location = data.get("location", "")

    if not beneficiary or not name or not bvn:
        return jsonify({"error": "beneficiary_address, name, and bvn are required"}), 400

    try:
        checksum = Web3.to_checksum_address(beneficiary)
        fn = contract.functions.registerBeneficiary(checksum, name, bvn, phone, location)
        tx_hash, receipt = build_and_send_tx(fn, account)
        return jsonify({
            "status": "success",
            "tx_hash": tx_hash,
            "block_number": receipt.blockNumber,
            "gas_used": receipt.gasUsed,
        })
    except Exception as exc:
        logger.exception("register_beneficiary failed")
        return jsonify({"error": str(exc)}), 400


@app.route("/api/admin/allocate-aid", methods=["POST"])
@require_admin
def allocate_aid():
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    account = get_admin_account()
    data = request.get_json(force=True) or {}
    beneficiary = data.get("beneficiary_address")
    aid_type = data.get("aid_type", "")
    amount = data.get("amount")

    if not beneficiary or not aid_type or amount is None:
        return jsonify({"error": "beneficiary_address, aid_type, and amount are required"}), 400

    try:
        amount_int = int(amount)
        checksum = Web3.to_checksum_address(beneficiary)
        fn = contract.functions.allocateAid(checksum, aid_type, amount_int)
        tx_hash, receipt = build_and_send_tx(fn, account)
        return jsonify({
            "status": "success",
            "tx_hash": tx_hash,
            "block_number": receipt.blockNumber,
            "gas_used": receipt.gasUsed,
        })
    except ValueError:
        return jsonify({"error": "amount must be an integer"}), 400
    except Exception as exc:
        logger.exception("allocate_aid failed")
        return jsonify({"error": str(exc)}), 400


@app.route("/api/beneficiary/claim-aid", methods=["POST"])
def claim_aid():
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    data = request.get_json(force=True) or {}
    aid_id = data.get("aid_id")
    private_key = data.get("private_key")

    if aid_id is None or not private_key:
        return jsonify({"error": "aid_id and private_key are required"}), 400

    try:
        account = w3.eth.account.from_key(private_key)
        fn = contract.functions.claimAid(int(aid_id))
        tx_hash, receipt = build_and_send_tx(fn, account)
        return jsonify({
            "status": "success",
            "tx_hash": tx_hash,
            "block_number": receipt.blockNumber,
            "gas_used": receipt.gasUsed,
        })
    except Exception as exc:
        logger.exception("claim_aid failed")
        return jsonify({"error": str(exc)}), 400


@app.route("/api/admin/set-beneficiary-status", methods=["POST"])
@require_admin
def set_beneficiary_status():
    if not contract:
        return jsonify({"error": "Contract not configured"}), 503
    account = get_admin_account()
    data = request.get_json(force=True) or {}
    beneficiary = data.get("beneficiary_address")
    is_active = data.get("is_active", True)

    if not beneficiary:
        return jsonify({"error": "beneficiary_address is required"}), 400

    try:
        checksum = Web3.to_checksum_address(beneficiary)
        fn = contract.functions.setBeneficiaryStatus(checksum, bool(is_active))
        tx_hash, receipt = build_and_send_tx(fn, account)
        return jsonify({
            "status": "success",
            "tx_hash": tx_hash,
            "block_number": receipt.block_number if hasattr(receipt, 'block_number') else receipt.blockNumber,
            "gas_used": receipt.gasUsed,
        })
    except Exception as exc:
        logger.exception("set_beneficiary_status failed")
        return jsonify({"error": str(exc)}), 400


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5001")))
