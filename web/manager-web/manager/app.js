const TENANT_ENDPOINT = "/api/manager/tenants";
const SUMMARY_ENDPOINT = "/api/manager/stock-summary";
const SESSION_KEY = "kms-session-manager";
const REQUIRED_GROUP = "MANAGER";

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
  window.location.href = `/manager/login.html?target=${target}&reason=${issue}`;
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
    document.getElementById("sso-user").textContent = "manager.admin";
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
  if (!groups.includes(REQUIRED_GROUP)) {
    clearSession();
    redirectToLogin("forbidden-group");
  }

  accessToken = session.accessToken;
  updateIdentityFromClaims(claims, groups);
}

const summaryTable = document.getElementById("summary-table");
const bars = document.getElementById("bars");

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

function parseStatus(response) {
  return response && response.active ? "ACTIVE" : "INACTIVE";
}

function renderStatuses(statuses) {
  document.getElementById("agent1-status").textContent = statuses.agent1;
  document.getElementById("agent2-status").textContent = statuses.agent2;
}

function renderTable(rows) {
  summaryTable.innerHTML = rows
    .slice(0, 20)
    .map(
      (row) =>
        `<tr><td>${row.sku}</td><td>${row.name}</td><td>${row.agent1Quantity}</td><td>${row.agent2Quantity}</td><td><strong>${row.totalQuantity}</strong></td></tr>`
    )
    .join("");

  if (!rows.length) {
    summaryTable.innerHTML = '<tr><td colspan="5">Chua co du lieu tu agent1/agent2.</td></tr>';
  }
}

function renderMetrics(summary) {
  document.getElementById("sku-total").textContent = String(summary.totalSku || 0);
  document.getElementById("quantity-total").textContent = String(summary.totalQuantity || 0);
  document.getElementById("agent1-total").textContent = String(summary.agent1TotalQuantity || 0);
  document.getElementById("agent2-total").textContent = String(summary.agent2TotalQuantity || 0);
}

function renderBars(rows) {
  const top = rows.slice(0, 8);
  const max = Math.max(1, ...top.map((item) => item.totalQuantity));

  bars.innerHTML = top
    .map((item) => {
      const ratioA1 = item.agent1Quantity / max;
      const ratioA2 = item.agent2Quantity / max;
      return `<div class="bar-row">
        <span>${item.sku}</span>
        <div class="stack"><div class="fill-a1" style="width:${Math.max(4, Math.round(ratioA1 * 100))}%"></div></div>
        <div class="stack"><div class="fill-a2" style="width:${Math.max(4, Math.round(ratioA2 * 100))}%"></div></div>
        <strong>${item.totalQuantity}</strong>
      </div>`;
    })
    .join("");

  if (!top.length) {
    bars.innerHTML = "<p>Khong co SKU de hien thi.</p>";
  }
}

function updateTenantStatus(tenantId, active) {
  return requestJson(`${TENANT_ENDPOINT}/${tenantId}/status`, {
    method: "PUT",
    headers: {
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      active,
      reason: active ? "manual-enable-from-manager-web" : "manual-disable-from-manager-web",
      updatedBy: "manager-web",
    }),
  });
}

function refreshAll() {
  return Promise.all([
    requestJson(`${TENANT_ENDPOINT}/agent1/status`).catch(() => ({ active: true })),
    requestJson(`${TENANT_ENDPOINT}/agent2/status`).catch(() => ({ active: true })),
    requestJson(SUMMARY_ENDPOINT).catch(() => ({ items: [] })),
  ]).then(([agent1Status, agent2Status, summary]) => {
    renderStatuses({
      agent1: parseStatus(agent1Status),
      agent2: parseStatus(agent2Status),
    });

    const rows = Array.isArray(summary.items) ? summary.items : [];
    renderTable(rows);
    renderMetrics(summary);
    renderBars(rows);
  });
}

document.getElementById("agent1-disable").addEventListener("click", () => {
  updateTenantStatus("agent1", false).then(refreshAll).catch(console.error);
});

document.getElementById("agent1-enable").addEventListener("click", () => {
  updateTenantStatus("agent1", true).then(refreshAll).catch(console.error);
});

document.getElementById("agent2-disable").addEventListener("click", () => {
  updateTenantStatus("agent2", false).then(refreshAll).catch(console.error);
});

document.getElementById("agent2-enable").addEventListener("click", () => {
  updateTenantStatus("agent2", true).then(refreshAll).catch(console.error);
});

document.getElementById("refresh-data").addEventListener("click", refreshAll);

ensureAuthenticated()
  .then(() => refreshAll())
  .catch((error) => {
    if (error && error.message === "REDIRECTING_TO_LOGIN") {
      return;
    }
    console.error(error);
  });
