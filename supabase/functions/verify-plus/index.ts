// خطوتك — © 0xF8D
//
// verify-plus: التطبيق يرسل إيصال الشراء (JWS موقّع من أبل)، والدالة تتأكد إنه:
//   - موقّع من أبل فعلاً (سلسلة الشهادات توصل لـ Apple Root CA - G3)
//   - لتطبيق خطوتك ولمنتج بلس
//   - مو مسترجع (refund)
// وبعدها بس يتفعّل بلس في السيرفر. ما تحتاج أي سر من أبل.

import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import * as x509 from "npm:@peculiar/x509@1.12.3";
import { compactVerify, importX509 } from "npm:jose@5.9.6";

const BUNDLE = "com.f8d.steps";
const PRODUCTS = ["com.f8d.steps.plus", "com.f8d.steps.plus.offer", "com.f8d.steps.plus.6m", "com.f8d.steps.plus.1y"];
// بصمة شهادة Apple Root CA - G3 (SHA-256)
const APPLE_ROOT_G3 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

function hex(buf: ArrayBuffer): string {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function pem(b64: string): string {
  return `-----BEGIN CERTIFICATE-----\n${b64.match(/.{1,64}/g)!.join("\n")}\n-----END CERTIFICATE-----`;
}

async function verifyJWS(jws: string): Promise<Record<string, unknown>> {
  const header = JSON.parse(new TextDecoder().decode(
    Uint8Array.from(atob(jws.split(".")[0].replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0)),
  ));
  const chain: string[] = header.x5c;
  if (header.alg !== "ES256" || !Array.isArray(chain) || chain.length !== 3) throw new Error("bad_header");
  const [leaf, mid, root] = chain.map((c) => new x509.X509Certificate(c));

  // الجذر لازم يكون شهادة أبل نفسها
  const fp = hex(await crypto.subtle.digest("SHA-256", root.rawData));
  if (fp !== APPLE_ROOT_G3) throw new Error("bad_root");
  // كل شهادة موقّعة من اللي فوقها، وكلها سارية
  const now = new Date();
  if (!(await mid.verify({ publicKey: await root.publicKey.export(), date: now }))) throw new Error("bad_mid");
  if (!(await leaf.verify({ publicKey: await mid.publicKey.export(), date: now }))) throw new Error("bad_leaf");
  // علامات أبل في الشهادات (إيصالات الآب ستور)
  if (!leaf.extensions.some((e) => e.type === "1.2.840.113635.100.6.11.1")) throw new Error("bad_leaf_oid");
  if (!mid.extensions.some((e) => e.type === "1.2.840.113635.100.6.2.1")) throw new Error("bad_mid_oid");

  const key = await importX509(pem(chain[0]), "ES256");
  const { payload } = await compactVerify(jws, key);
  return JSON.parse(new TextDecoder().decode(payload));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    const { p_id, p_secret, jws } = await req.json();
    if (typeof p_id !== "string" || typeof p_secret !== "string" || typeof jws !== "string") {
      return Response.json({ error: "bad_request" }, { status: 400, headers: cors });
    }
    // نفس الجهاز صاحب الحساب
    const { error: authErr } = await db.rpc("darbak_check", { p_id, p_secret });
    if (authErr) return Response.json({ error: "auth" }, { status: 403, headers: cors });

    const t = await verifyJWS(jws);
    if (t.bundleId !== BUNDLE || !PRODUCTS.includes(String(t.productId))) {
      return Response.json({ error: "wrong_product" }, { status: 400, headers: cors });
    }
    // شغّال: مو مسترجع، ومو منتهي (للاشتراك: نتأكد إن تاريخ الانتهاء ما عدّى)
    const notExpired = !t.expiresDate || Number(t.expiresDate) > Date.now();
    const active = !t.revocationDate && notExpired;
    const tx = String(t.originalTransactionId ?? t.transactionId);
    const date = Number(t.originalPurchaseDate ?? t.purchaseDate ?? Date.now()) / 1000;
    const { error } = await db.rpc("darbak_plus_verified", {
      p_member: p_id, p_tx: tx, p_product: String(t.productId), p_date: date,
      p_env: String(t.environment ?? ""), p_active: active,
    });
    if (error) return Response.json({ error: error.message }, { status: 400, headers: cors });
    return Response.json({ ok: true, active }, { headers: cors });
  } catch (e) {
    console.log("verify error", e);
    return Response.json({ error: String((e as Error).message ?? e) }, { status: 400, headers: cors });
  }
});
