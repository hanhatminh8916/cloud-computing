const AGENT_ID = "agent1";
const API_BASE = `/api/${AGENT_ID}`;
const SESSION_KEY = "kms-session-agent1";
const REQUIRED_GROUP = "AGENT1";

let authConfig = null;
let accessToken = "";

function decodeJwtPayload(token) {
  const [, payload] = String(token || "").split(".");
  if (!payload) {
    return {};
  }

  const normalized = payload.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized.padEnd(normalized.length + ((4 - (normalized.length % 4)) % 4), "=");
  try {
    return JSON.parse(atob(padded));
  } catch (_) {
    return {};
  }
}

function getStoredSession() {
  try {
    const raw = localStorage.getItem(SESSION_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch (_) {
    return null;
  }
}

function saveSession(session) {
  localStorage.setItem(SESSION_KEY, JSON.stringify(session));
}

function clearSession() {
  localStorage.removeItem(SESSION_KEY);
  accessToken = "";
}

function redirectToLogin(reason = "auth-required") {
  const target = encodeURIComponent(window.location.pathname);
  const issue = encodeURIComponent(reason);
  window.location.href = `/agent1/login.html?target=${target}&reason=${issue}`;
  throw new Error("REDIRECTING_TO_LOGIN");
}

function normalizeGroups(claims) {
  const raw = claims["cognito:groups"];
  const groups = Array.isArray(raw) ? raw : [];
  return groups.map((group) => String(group || "").trim().toUpperCase()).filter(Boolean);
}

async function loadAuthConfig() {
  if (authConfig) {
    return authConfig;
  }

  const response = await fetch("/api/auth/config");
  if (!response.ok) {
    throw new Error("Khong lay duoc cau hinh SSO");
  }

  authConfig = await response.json();
  return authConfig;
}

async function refreshAccessToken(session) {
  const response = await fetch(`https://cognito-idp.${authConfig.region}.amazonaws.com/`, {
    method: "POST",
    headers: {
      "Content-Type": "application/x-amz-json-1.1",
      "X-Amz-Target": "AWSCognitoIdentityProviderService.InitiateAuth",
    },
    body: JSON.stringify({
      AuthFlow: "REFRESH_TOKEN_AUTH",
      ClientId: authConfig.clientId,
      AuthParameters: {
        REFRESH_TOKEN: session.refreshToken,
      },
    }),
  });

  const payload = await response.json();
  if (!response.ok || payload.__type) {
    throw new Error(payload.message || "Khong refresh duoc token");
  }

  const authResult = payload.AuthenticationResult || {};
  const expiresIn = Number(authResult.ExpiresIn || 3600);
  const nextSession = {
    ...session,
    accessToken: authResult.AccessToken || session.accessToken,
    idToken: authResult.IdToken || session.idToken,
    expiresAt: Date.now() + expiresIn * 1000,
  };

  saveSession(nextSession);
  return nextSession;
}

function updateIdentityFromClaims(claims, groups) {
  document.getElementById("sso-user").textContent = claims["cognito:username"] || claims.username || claims.email || "unknown";
  document.getElementById("sso-role").textContent = groups.join(", ") || REQUIRED_GROUP;
}

async function ensureAuthenticated() {
  const config = await loadAuthConfig();
  if (!config.ssoEnabled) {
    document.getElementById("sso-user").textContent = "agent1.operator";
    document.getElementById("sso-role").textContent = REQUIRED_GROUP;
    return;
  }

  if (!config.clientId || !config.region) {
    throw new Error("Cau hinh Cognito chua day du (clientId/region)");
  }

  let session = getStoredSession();
  if (!session || !session.accessToken) {
    redirectToLogin("missing-session");
  }

  if (Date.now() > Number(session.expiresAt || 0) - 15000) {
    if (!session.refreshToken) {
      clearSession();
      redirectToLogin("session-expired");
    }

    try {
      session = await refreshAccessToken(session);
    } catch (_) {
      clearSession();
      redirectToLogin("refresh-failed");
    }
  }

  const claims = decodeJwtPayload(session.idToken || session.accessToken);
  const groups = normalizeGroups(claims);
  const authorized = groups.includes(REQUIRED_GROUP) || groups.includes("MANAGER");

  if (!authorized) {
    clearSession();
    redirectToLogin("forbidden-group");
  }

  accessToken = session.accessToken;
  updateIdentityFromClaims(claims, groups);
}

const materialForm = document.getElementById("material-form");
const stockForm = document.getElementById("stock-form");
const materialTable = document.getElementById("material-table");
const stockTable = document.getElementById("stock-table");
const stockBars = document.getElementById("stock-bars");
const tenantStatus = document.getElementById("tenant-status");
const tenantWarning = document.getElementById("tenant-warning");

let materials = [];
let stockEvents = [];
let tenantState = "ACTIVE";

function withUnit(description, unit) {
  const safeDescription = String(description || "").trim();
  return `[unit=${unit}] ${safeDescription}`.trim();
}

function parseUnit(description) {
  const source = String(description || "");
  const match = source.match(/\[unit=([^\]]+)\]/i);
  return match ? match[1] : "-";
}

function requestJson(url, options = {}) {
  const headers = new Headers(options.headers || {});
  if (accessToken) {
    headers.set("Authorization", `Bearer ${accessToken}`);
  }

  return fetch(url, { ...options, headers }).then(async (response) => {
    if (response.status === 401 && authConfig && authConfig.ssoEnabled) {
      clearSession();
      redirectToLogin("unauthorized");
    }

    if (!response.ok) {
      const text = await response.text();
      throw new Error(text || `Request failed: ${response.status}`);
    }

    const contentType = response.headers.get("content-type") || "";
    if (contentType.includes("application/json")) {
      return response.json();
    }
    return {};
  });
}

function showWarning(message) {
  if (!message) {
    tenantWarning.classList.add("hidden");
    return;
  }
  tenantWarning.textContent = message;
  tenantWarning.classList.remove("hidden");
}

function updateTenantState(active) {
  tenantState = active ? "ACTIVE" : "INACTIVE";
  tenantStatus.textContent = tenantState;

  const disabled = tenantState === "INACTIVE";
  const buttons = [materialForm.querySelector("button"), stockForm.querySelector("button")];
  buttons.forEach((button) => {
    button.disabled = disabled;
  });

  if (disabled) {
    showWarning("Tai khoan agent1 da bi tam ngung. Khong the tao vat lieu hoac nhap kho.");
  } else {
    showWarning("");
  }
}

function loadTenantStatus() {
  return requestJson(`${API_BASE}/tenant-status`)
    .then((status) => {
      updateTenantState(Boolean(status.active));
      return status;
    })
    .catch((error) => {
      showWarning(`Khong lay duoc tenant status: ${error.message}`);
      updateTenantState(true);
      return null;
    });
}

function loadProducts() {
  return requestJson(`${API_BASE}/products`).then((products) => {
    materials = Array.isArray(products) ? products : [];
  });
}

function loadStockRows() {
  const tasks = materials.map((product) =>
    requestJson(`${API_BASE}/inventory/${product.id}/stock/all`)
      .then((rows) => ({ product, rows: Array.isArray(rows) ? rows : [] }))
      .catch(() => ({ product, rows: [] }))
  );

  return Promise.all(tasks).then((groups) => {
    const allRows = [];
    groups.forEach(({ product, rows }) => {
      rows.forEach((row) => {
        allRows.push({
          sku: product.sku,
          warehouse: row.warehouseId,
          quantity: Number(row.availableQuantity || 0) + Number(row.reservedQuantity || 0),
          createdAt: row.updatedAt || new Date().toISOString(),
        });
      });
    });
    stockEvents = allRows.sort((left, right) => new Date(right.createdAt) - new Date(left.createdAt));
  });
}

function refreshAll() {
  return loadTenantStatus()
    .then(() => loadProducts())
    .then(() => loadStockRows())
    .then(() => {
      renderTables();
      renderStats();
    })
    .catch((error) => {
      showWarning(`Khong dong bo duoc du lieu: ${error.message}`);
    });
}

function renderTables() {
  materialTable.innerHTML = materials
    .slice(0, 8)
    .map(
      (item) =>
        `<tr><td>${item.sku}</td><td>${item.name}</td><td>${item.category || "-"}</td><td>${Number(item.price || 0).toFixed(2)}</td><td>${parseUnit(item.description)}</td></tr>`
    )
    .join("");

  stockTable.innerHTML = stockEvents
    .slice(0, 8)
    .map(
      (event) =>
        `<tr><td>${event.sku}</td><td>${event.warehouse}</td><td>${event.quantity}</td><td>${new Date(event.createdAt).toLocaleTimeString()}</td></tr>`
    )
    .join("");
}

function renderStats() {
  const totalStock = stockEvents.reduce((sum, item) => sum + Number(item.quantity || 0), 0);
  const warehouseCount = new Set(stockEvents.map((item) => item.warehouse)).size;

  document.getElementById("material-count").textContent = String(materials.length);
  document.getElementById("stock-total").textContent = String(totalStock);
  document.getElementById("warehouse-count").textContent = String(warehouseCount);

  const totalsBySku = stockEvents.reduce((acc, item) => {
    acc[item.sku] = (acc[item.sku] || 0) + Number(item.quantity || 0);
    return acc;
  }, {});

  const rows = Object.entries(totalsBySku)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 8);
  const max = Math.max(1, ...rows.map(([, qty]) => qty));

  stockBars.innerHTML = rows
    .map(([sku, qty]) => {
      const width = Math.max(8, Math.round((qty / max) * 100));
      return `<div class="bar-item"><span>${sku}</span><div class="bar-track"><div class="bar-fill" style="width:${width}%"></div></div><strong>${qty}</strong></div>`;
    })
    .join("");

  if (!rows.length) {
    stockBars.innerHTML = "<p>Chua co du lieu ton kho.</p>";
  }
}

materialForm.addEventListener("submit", (event) => {
  event.preventDefault();
  if (tenantState === "INACTIVE") {
    return;
  }

  const form = new FormData(materialForm);
  const payload = {
    sku: String(form.get("sku") || "").trim().toUpperCase(),
    name: String(form.get("name") || "").trim(),
    category: String(form.get("category") || "").trim(),
    price: Number(form.get("price") || 0),
    description: withUnit(String(form.get("description") || "").trim(), String(form.get("unit") || "").trim()),
  };

  requestJson(`${API_BASE}/products`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  })
    .then(() => {
      materialForm.reset();
      return refreshAll();
    })
    .catch((error) => {
      showWarning(`Khong tao duoc vat lieu: ${error.message}`);
    });
});

stockForm.addEventListener("submit", (event) => {
  event.preventDefault();
  if (tenantState === "INACTIVE") {
    return;
  }

  const form = new FormData(stockForm);
  const sku = String(form.get("sku") || "").trim().toUpperCase();
  const matchedProduct = materials.find((item) => String(item.sku || "").toUpperCase() === sku);
  if (!matchedProduct) {
    showWarning(`Khong tim thay SKU ${sku}. Ban can tao vat lieu truoc.`);
    return;
  }

  const payload = {
    productId: matchedProduct.id,
    warehouseId: String(form.get("warehouse") || "").trim(),
    quantity: Number(form.get("quantity") || 0),
  };

  requestJson(`${API_BASE}/inventory/stock`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  })
    .then(() => {
      stockForm.reset();
      return refreshAll();
    })
    .catch((error) => {
      showWarning(`Khong cap nhat duoc ton kho: ${error.message}`);
    });
});

ensureAuthenticated()
  .then(() => refreshAll())
  .catch((error) => {
    if (error && error.message === "REDIRECTING_TO_LOGIN") {
      return;
    }
    showWarning(`Khong khoi tao duoc phien dang nhap: ${error.message}`);
  });
