import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("APP_ORIGIN") ?? "http://localhost:5173",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function b64(bytes: Uint8Array) {
  let binary = "";
  bytes.forEach((b) => binary += String.fromCharCode(b));
  return btoa(binary);
}
function fromB64(value: string) {
  const binary = atob(value);
  return Uint8Array.from(binary, c => c.charCodeAt(0));
}
function clean(value: unknown, max = 200) {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: cors });

  try {
    const authHeader = req.headers.get("Authorization") || "";
    const token = authHeader.replace(/^Bearer\s+/i, "");
    if (!token) return new Response("Unauthorized", { status: 401, headers: cors });

    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const keyB64 = Deno.env.get("IDENTITY_ENCRYPTION_KEY_BASE64")!;
    if (!url || !serviceKey || !keyB64) throw new Error("Server secrets are not configured.");

    const admin = createClient(url, serviceKey);
    const { data: authData, error: authError } = await admin.auth.getUser(token);
    if (authError || authData.user?.app_metadata?.role !== "admin") {
      return new Response("Admin access required", { status: 403, headers: cors });
    }

    const body = await req.json();
    const docType = clean(body.document_type, 20);
    const documentNumber = clean(body.document_number, 32).replace(/\s/g, "").toUpperCase();
    let ciphertext: string | null = null;
    let last4: string | null = null;

    if (documentNumber) {
      if (body.identity_data_consent !== true) throw new Error("Separate consent is required to collect an identity document number.");
      if (!["aadhaar", "pan"].includes(docType)) throw new Error("Choose Aadhaar or PAN.");
      if (docType === "aadhaar" && !/^\d{12}$/.test(documentNumber)) throw new Error("Aadhaar number must contain 12 digits.");
      if (docType === "pan" && !/^[A-Z]{5}[0-9]{4}[A-Z]$/.test(documentNumber)) throw new Error("Enter a valid PAN format.");
      const key = await crypto.subtle.importKey("raw", fromB64(keyB64), "AES-GCM", false, ["encrypt"]);
      const iv = crypto.getRandomValues(new Uint8Array(12));
      const encrypted = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, new TextEncoder().encode(documentNumber));
      ciphertext = `v1:${b64(iv)}:${b64(new Uint8Array(encrypted))}`;
      last4 = documentNumber.slice(-4);
    }

    const payload = {
      customer_id: body.customer_id,
      customer_name_snapshot: clean(body.customer_name_snapshot, 120),
      mobile_snapshot: clean(body.mobile_snapshot, 20),
      bank_name_snapshot: clean(body.bank_name_snapshot, 100) || null,
      card_last_four: clean(body.card_last_four, 4) || null,
      transaction_type: clean(body.transaction_type, 40),
      transaction_amount: body.transaction_amount ?? null,
      customer_charge_percent: body.customer_charge_percent ?? null,
      customer_charge_amount: body.customer_charge_amount ?? 0,
      renewal_charges: body.renewal_charges ?? null,
      document_type: docType || null,
      document_number_last4: last4,
      consent_given: body.consent_given === true,
      identity_data_consent: body.identity_data_consent === true,
      identity_data_consent_at: body.identity_data_consent === true ? new Date().toISOString() : null,
      consented_by_name: clean(body.consented_by_name, 120) || null,
      consented_at: body.consent_given === true ? new Date().toISOString() : null,
      consent_text_version: "v1",
    };

    const { data, error } = await admin.from("customer_consents").insert(payload)
      .select("id,consent_code,customer_name_snapshot,mobile_snapshot,bank_name_snapshot,card_last_four,transaction_type,transaction_amount,customer_charge_percent,customer_charge_amount,renewal_charges,document_type,document_number_last4,consented_at")
      .single();
    if (error) throw error;
    if (ciphertext && data) {
      const { error: secretError } = await admin.from("customer_identity_secrets").insert({
        consent_id: data.id, document_number_ciphertext: ciphertext
      });
      if (secretError) {
        await admin.from("customer_consents").delete().eq("id", data.id);
        throw secretError;
      }
    }
    const { id: _id, ...safeData } = data;
    return new Response(JSON.stringify(safeData), { status: 200, headers: { ...cors, "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : "Unexpected error" }), {
      status: 400, headers: { ...cors, "Content-Type": "application/json" },
    });
  }
});
