// خطوتك — © 0xF8D
//
// push: يرسل الإشعارات اللي في «صندوق الإرسال» (darbak_push_outbox) لأبل (APNs).
// السيرفر يصحّيها لحاله أول ما ينحط إشعار (pg_net)، ومحمية بكلمة سر (PUSH_SECRET).
//
// الأسرار المطلوبة (Edge Functions ← Secrets):
//   APNS_KEY      محتوى ملف ‎.p8 كامل (من BEGIN لين END)
//   APNS_KEY_ID   رقم المفتاح (10 خانات)
//   APNS_TEAM_ID  رقم الفريق (10 خانات)
//   PUSH_SECRET   أي كلمة سر طويلة (نفسها اللي في جدول darbak_push_cfg)

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const TOPIC = Deno.env.get("APNS_TOPIC") ?? "com.f8d.steps";
const HOST = "https://api.push.apple.com";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

// ── توقيع JWT لأبل (ES256)، نعيد استخدامه ٥٠ دقيقة ──
let cached: { jwt: string; at: number } | null = null;

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function apnsJWT(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && now - cached.at < 50 * 60) return cached.jwt;
  const pem = (Deno.env.get("APNS_KEY") ?? "")
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", kid: Deno.env.get("APNS_KEY_ID") }));
  const body = b64url(JSON.stringify({ iss: Deno.env.get("APNS_TEAM_ID"), iat: now }));
  const sig = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`)),
  );
  const jwt = `${head}.${body}.${b64url(sig)}`;
  cached = { jwt, at: now };
  return jwt;
}

type Row = { id: number; token: string; title: string; body: string; collapse: string | null };

async function send(row: Row, jwt: string): Promise<"ok" | "bad" | "retry"> {
  const headers: Record<string, string> = {
    authorization: `bearer ${jwt}`,
    "apns-topic": TOPIC,
    "apns-push-type": "alert",
    "apns-priority": "10",
  };
  if (row.collapse) headers["apns-collapse-id"] = row.collapse.slice(0, 64);
  const res = await fetch(`${HOST}/3/device/${row.token}`, {
    method: "POST",
    headers,
    body: JSON.stringify({ aps: { alert: { title: row.title, body: row.body }, sound: "default" } }),
  });
  if (res.ok) return "ok";
  const txt = await res.text();
  // الجهاز شال التطبيق أو الرمز غلط: نمسحه
  if (res.status === 410 || txt.includes("BadDeviceToken") || txt.includes("Unregistered")) return "bad";
  console.log("apns", res.status, txt);
  return "retry";
}

async function flush(): Promise<{ sent: number; bad: number }> {
  let sent = 0, bad = 0;
  for (let round = 0; round < 10; round++) {
    const { data, error } = await db.rpc("darbak_push_claim", { p_limit: 300 });
    if (error) throw error;
    const rows = (data ?? []) as Row[];
    if (rows.length === 0) break;
    const jwt = await apnsJWT();
    const ok: number[] = [];
    const badTokens: string[] = [];
    // ٢٠ طلب مع بعض
    for (let i = 0; i < rows.length; i += 20) {
      const part = rows.slice(i, i + 20);
      const results = await Promise.all(part.map((r) => send(r, jwt).catch(() => "retry" as const)));
      results.forEach((r, j) => {
        if (r === "ok") ok.push(part[j].id);
        if (r === "bad") { badTokens.push(part[j].token); ok.push(part[j].id); }
      });
    }
    sent += ok.length;
    bad += badTokens.length;
    const { error: e2 } = await db.rpc("darbak_push_done", { p_sent: ok, p_bad: badTokens });
    if (e2) throw e2;
    if (rows.length < 300) break;
  }
  return { sent, bad };
}

Deno.serve(async (req) => {
  if (req.headers.get("x-push-secret") !== Deno.env.get("PUSH_SECRET")) {
    return new Response("forbidden", { status: 403 });
  }
  try {
    const r = await flush();
    return Response.json(r);
  } catch (e) {
    console.log("flush error", e);
    return new Response(String(e), { status: 500 });
  }
});
