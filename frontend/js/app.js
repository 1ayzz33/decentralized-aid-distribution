/* ==========================================================================
   AidDistrib — Frontend Application
   Decentralized Application for Transparent Distribution of
   Palliative / Government Aid
   ========================================================================== */

(function () {
  "use strict";

  // ------------------------------------------------------------------
  // Configuration
  // ------------------------------------------------------------------
  const API_BASE = "/api";

  // ------------------------------------------------------------------
  // State
  // ------------------------------------------------------------------
  const state = {
    connected: false,
    chainId: null,
    account: null,
    contractAddress: null,
  };

  // ------------------------------------------------------------------
  // DOM elements
  // ------------------------------------------------------------------
  const els = {
    btnConnectWallet: document.getElementById("btn-connect-wallet"),
    chainBadge: document.getElementById("chain-badge"),
    statusSection: document.getElementById("status-section"),
    statOwner: document.getElementById("stat-owner"),
    statAidCount: document.getElementById("stat-aid-count"),
    statTotalAllocated: document.getElementById("stat-total-allocated"),
    statTotalClaimed: document.getElementById("stat-total-claimed"),
    tabs: document.querySelectorAll(".tab"),
    tabPanels: document.querySelectorAll(".tab-panel"),
    forms: {
      register: document.getElementById("form-register"),
      allocate: document.getElementById("form-allocate"),
      claim: document.getElementById("form-claim"),
    },
    msgs: {
      register: document.getElementById("msg-register"),
      allocate: document.getElementById("msg-allocate"),
      claim: document.getElementById("msg-claim"),
      admin: document.getElementById("msg-admin"),
    },
    inputLookup: document.getElementById("input-lookup"),
    btnLookup: document.getElementById("btn-lookup"),
    resultLookup: document.getElementById("result-lookup"),
    inputAdminAddr: document.getElementById("input-admin-addr"),
    inputAdminActive: document.getElementById("input-admin-active"),
    btnSetStatus: document.getElementById("btn-set-status"),
  };

  // ------------------------------------------------------------------
  // Helpers
  // ------------------------------------------------------------------
  function showMsg(targetEl, text, type = "error") {
    if (!targetEl) return;
    targetEl.textContent = text;
    targetEl.className = "msg " + type + " show";
    setTimeout(() => {
      targetEl.classList.remove("show");
    }, 6000);
  }

  function setLoading(btn, loading) {
    if (!btn) return;
    if (loading) {
      btn.setAttribute("disabled", "disabled");
      btn.dataset.origText = btn.textContent;
      btn.textContent = "Processing…";
    } else {
      btn.removeAttribute("disabled");
      if (btn.dataset.origText) {
        btn.textContent = btn.dataset.origText;
        delete btn.dataset.origText;
      }
    }
  }

  async function apiFetch(path, { method = "GET", body } = {}) {
    const opts = {
      method,
      headers: { "Content-Type": "application/json" },
    };
    if (body) opts.body = JSON.stringify(body);
    if (path.startsWith("/admin/")) {
      let tok = sessionStorage.getItem("adminToken");
      if (!tok) {
        tok = window.prompt("Enter the admin access token:") || "";
        sessionStorage.setItem("adminToken", tok);
      }
      opts.headers["X-Admin-Token"] = tok;
    }
    const res = await fetch(API_BASE + path, opts);
    const data = await res.json().catch(() => ({}));
    if (res.status === 401) sessionStorage.removeItem("adminToken");
    if (!res.ok) {
      const err = data.error || `Request failed (${res.status})`;
      throw new Error(err);
    }
    return data;
  }

  function shortAddr(addr) {
    if (!addr) return "—";
    return addr.slice(0, 6) + "…" + addr.slice(-4);
  }

  // ------------------------------------------------------------------
  // Tab switching
  // ------------------------------------------------------------------
  function openTab(tabName) {
    els.tabs.forEach((t) => {
      t.classList.toggle("active", t.dataset.tab === tabName);
    });
    els.tabPanels.forEach((p) => {
      p.classList.toggle("active", p.id === "tab-" + tabName);
    });
  }

  els.tabs.forEach((t) => {
    t.addEventListener("click", () => openTab(t.dataset.tab));
  });

  // ------------------------------------------------------------------
  // Wallet connection (simulated for demo; works with any Web3 provider)
  // ------------------------------------------------------------------
  async function connectWallet() {
    if (!window.ethereum) {
      showMsg(
        els.msgs.register,
        "No Web3 provider detected. Install MetaMask or use a compatible wallet.",
        "error"
      );
      return;
    }
    try {
      const accounts = await window.ethereum.request({
        method: "eth_requestAccounts",
      });
      const chainId = await window.ethereum.request({ method: "eth_chainId" });

      state.connected = true;
      state.account = accounts[0];
      state.chainId = parseInt(chainId, 16);

      els.btnConnectWallet.textContent = shortAddr(state.account);
      els.btnConnectWallet.classList.add("btn-primary");
      els.chainBadge.textContent = "Chain " + state.chainId;
      els.chainBadge.className = "badge";

      showMsg(
        els.msgs.register,
        "Connected: " + shortAddr(state.account),
        "success"
      );

      await loadContractInfo();
    } catch (err) {
      showMsg(els.msgs.register, "Connection failed: " + err.message, "error");
    }
  }

  els.btnConnectWallet.addEventListener("click", connectWallet);

  // ------------------------------------------------------------------
  // Load contract stats
  // ------------------------------------------------------------------
  async function loadContractInfo() {
    try {
      const info = await apiFetch("/contract/info");
      els.statOwner.textContent = shortAddr(info.owner);
      els.statAidCount.textContent = info.aid_count;
      els.statTotalAllocated.textContent = info.total_aid_allocated;
      els.statTotalClaimed.textContent = info.total_aid_claimed;
      els.contractAddress = info.owner;
      els.statusSection.style.display = "block";
    } catch (err) {
      console.warn("Could not load contract info:", err.message);
      els.statusSection.style.display = "none";
    }
  }

  // ------------------------------------------------------------------
  // Form: Register Beneficiary
  // ------------------------------------------------------------------
  els.forms.register.addEventListener("submit", async (e) => {
    e.preventDefault();
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true);
    showMsg(els.msgs.register, "");

    try {
      const payload = {
        beneficiary_address: e.target.elements.beneficiary_address.value.trim(),
        name: e.target.elements.name.value.trim(),
        bvn: e.target.elements.bvn.value.trim(),
        phone: e.target.elements.phone.value.trim(),
        location: e.target.elements.location.value.trim(),
      };

      const data = await apiFetch("/admin/register-beneficiary", {
        method: "POST",
        body: payload,
      });

      showMsg(
        els.msgs.register,
        "Beneficiary registered. Tx: " + data.tx_hash.slice(0, 10) + "…",
        "success"
      );
      e.target.reset();
      await loadContractInfo();
    } catch (err) {
      showMsg(els.msgs.register, err.message, "error");
    } finally {
      setLoading(btn, false);
    }
  });

  // ------------------------------------------------------------------
  // Form: Allocate Aid
  // ------------------------------------------------------------------
  els.forms.allocate.addEventListener("submit", async (e) => {
    e.preventDefault();
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true);
    showMsg(els.msgs.allocate, "");

    try {
      const payload = {
        beneficiary_address: e.target.elements.beneficiary_address.value.trim(),
        aid_type: e.target.elements.aid_type.value,
        amount: parseInt(e.target.elements.amount.value, 10),
      };

      const data = await apiFetch("/admin/allocate-aid", {
        method: "POST",
        body: payload,
      });

      showMsg(
        els.msgs.allocate,
        "Aid allocated. Tx: " + data.tx_hash.slice(0, 10) + "…",
        "success"
      );
      e.target.reset();
      await loadContractInfo();
    } catch (err) {
      showMsg(els.msgs.allocate, err.message, "error");
    } finally {
      setLoading(btn, false);
    }
  });

  // ------------------------------------------------------------------
  // Form: Claim Aid
  // ------------------------------------------------------------------
  els.forms.claim.addEventListener("submit", async (e) => {
    e.preventDefault();
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true);
    showMsg(els.msgs.claim, "");

    try {
      const payload = {
        aid_id: parseInt(e.target.elements.aid_id.value, 10),
        private_key: e.target.elements.private_key.value.trim(),
      };

      const data = await apiFetch("/beneficiary/claim-aid", {
        method: "POST",
        body: payload,
      });

      showMsg(
        els.msgs.claim,
        "Aid claimed. Tx: " + data.tx_hash.slice(0, 10) + "…",
        "success"
      );
      e.target.reset();
      await loadContractInfo();
    } catch (err) {
      showMsg(els.msgs.claim, err.message, "error");
    } finally {
      setLoading(btn, false);
    }
  });

  // ------------------------------------------------------------------
  // Lookup Records
  // ------------------------------------------------------------------
  els.btnLookup.addEventListener("click", async () => {
    const query = els.inputLookup.value.trim();
    if (!query) {
      showMsg(els.msgs.register, "Enter an address or aid ID.", "error");
      return;
    }

    els.resultLookup.style.display = "none";

    try {
      // Try aid ID lookup first (numeric)
      const aidId = parseInt(query, 10);
      if (!isNaN(aidId) && aidId >= 0) {
        const data = await apiFetch("/aid/" + aidId);
        renderLookupResult(data);
        return;
      }

      // Otherwise treat as beneficiary address
      const data = await apiFetch("/beneficiary/" + query);
      renderLookupResult(data);
    } catch (err) {
      els.resultLookup.style.display = "block";
      els.resultLookup.innerHTML =
        '<div style="color:var(--danger);">No record found: ' +
        escapeHtml(err.message) + "</div>";
    }
  });

  function renderLookupResult(data) {
    els.resultLookup.style.display = "block";

    if (data.id !== undefined && data.aid_type !== undefined) {
      // It's an aid allocation
      els.resultLookup.innerHTML = `
        <div class="kv">
          <div><label>Aid ID</label><span>${escapeHtml(String(data.id))}</span></div>
          <div><label>Beneficiary</label><span>${escapeHtml(data.beneficiary)}</span></div>
          <div><label>Aid Type</label><span>${escapeHtml(data.aid_type)}</span></div>
          <div><label>Amount</label><span>${data.amount}</span></div>
          <div><label>Claimed</label><span>${data.is_claimed ? "Yes" : "No"}</span></div>
          <div><label>Allocated At</label><span>${formatTs(data.allocated_at)}</span></div>
          <div><label>Claimed At</label><span>${data.claimed_at ? formatTs(data.claimed_at) : "—"}</span></div>
        </div>
      `;
    } else {
      // It's a beneficiary
      els.resultLookup.innerHTML = `
        <div class="kv">
          <div><label>Address</label><span>${escapeHtml(data.addr)}</span></div>
          <div><label>Name</label><span>${escapeHtml(data.name)}</span></div>
          <div><label>BVN</label><span>${escapeHtml(data.bvn)}</span></div>
          <div><label>Phone</label><span>${escapeHtml(data.phone || "—")}</span></div>
          <div><label>Location</label><span>${escapeHtml(data.location || "—")}</span></div>
          <div><label>Registered</label><span>${data.is_registered ? "Yes" : "No"}</span></div>
          <div><label>Active</label><span>${data.is_active ? "Yes" : "No"}</span></div>
          <div><label>Aid IDs</label><span>${(data.aid_ids || []).join(", ") || "—"}</span></div>
        </div>
      `;
    }
  }

  function escapeHtml(text) {
    const div = document.createElement("div");
    div.textContent = text;
    return div.innerHTML;
  }

  function formatTs(ts) {
    if (!ts) return "—";
    try {
      return new Date(parseInt(ts, 10) * 1000).toLocaleString();
    } catch {
      return String(ts);
    }
  }

  // ------------------------------------------------------------------
  // Admin: Set Beneficiary Status
  // ------------------------------------------------------------------
  els.btnSetStatus.addEventListener("click", async () => {
    const addr = els.inputAdminAddr.value.trim();
    const isActive = els.inputAdminActive.value === "true";
    if (!addr) {
      showMsg(els.msgs.admin, "Enter a beneficiary address.", "error");
      return;
    }

    setLoading(els.btnSetStatus, true);
    showMsg(els.msgs.admin, "");

    try {
      await apiFetch("/admin/set-beneficiary-status", {
        method: "POST",
        body: { beneficiary_address: addr, is_active: isActive },
      });
      showMsg(
        els.msgs.admin,
        "Beneficiary " + (isActive ? "activated" : "deactivated") + ".",
        "success"
      );
      els.inputAdminAddr.value = "";
    } catch (err) {
      showMsg(els.msgs.admin, err.message, "error");
    } finally {
      setLoading(els.btnSetStatus, false);
    }
  });

  // ------------------------------------------------------------------
  // Initialize
  // ------------------------------------------------------------------
  openTab("register");

  // Attempt to load contract info on start (works if backend is running)
  loadContractInfo().catch(() => {
    // Backend may not be running yet; that's OK for the demo UI.
  });
})();
