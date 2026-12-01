export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "BMW Light Studio log receiver" }, 200);
    }

    if (request.method !== "POST" || url.pathname !== "/api/diagnostics") {
      return json({ error: "not_found" }, 404);
    }

    const supplied = request.headers.get("Authorization") || "";
    const expected = env.LOG_TOKEN || "";
    if (!expected || !constantTimeEqual(supplied, `Bearer ${expected}`)) {
      return json({ error: "unauthorized" }, 401);
    }

    const idempotencyKey = request.headers.get("Idempotency-Key") || "";
    if (!/^[0-9a-fA-F-]{36}$/.test(idempotencyKey)) {
      return json({ error: "invalid_idempotency_key" }, 400);
    }

    const declaredLength = Number(request.headers.get("Content-Length") || "0");
    if (declaredLength > 1_000_000) {
      return json({ error: "payload_too_large" }, 413);
    }

    let payload;
    try {
      payload = await request.json();
    } catch {
      return json({ error: "invalid_json" }, 400);
    }

    if (!payload || payload.reportID !== idempotencyKey ||
        payload.application !== "BMW Light Studio" ||
        typeof payload.generatedAt !== "string" ||
        typeof payload.report !== "string" ||
        payload.report.length < 100 ||
        payload.report.length > 900_000 ||
        !payload.report.includes("BMW LIGHT STUDIO") ||
        !payload.report.includes("КОНЕЦ ОТЧЁТА")) {
      return json({ error: "invalid_report" }, 400);
    }

    const key = `report:${idempotencyKey}`;
    const existing = await env.LOGS.get(key);
    if (existing) {
      return json({ accepted: true, duplicate: true, reportID: idempotencyKey }, 200);
    }

    const record = {
      reportID: idempotencyKey,
      receivedAt: new Date().toISOString(),
      generatedAt: payload.generatedAt,
      application: payload.application,
      report: payload.report
    };

    // Return 2xx only after the complete report has been stored in KV.
    await env.LOGS.put(key, JSON.stringify(record), {
      metadata: { reportID: idempotencyKey, receivedAt: record.receivedAt }
    });

    return json({ accepted: true, duplicate: false, reportID: idempotencyKey }, 201);
  }
};

function json(body, status) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store"
    }
  });
}

function constantTimeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
