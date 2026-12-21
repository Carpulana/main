// DryRun-Tests fuer W-ROUTE-SAMPLES-20261221 (lokal, gemockt, ohne Netz/Secrets)
import assert from "node:assert/strict";
const dir = process.argv[2];
const orig = (await import(dir + "/router_orig.mjs")).default;
const neu = (await import(dir + "/router_new.mjs")).default;

// Provider-Mock: Azure antwortet immer gleich
globalThis.fetch = async (url, init) => new Response(JSON.stringify({
  model: "mock-model", choices: [{ message: { content: "Antwort" } }],
  usage: { prompt_tokens: 11, completion_tokens: 7, total_tokens: 18 }
}), { status: 200, headers: { "Content-Type": "application/json" } });

function makeEnv(extra = {}, { kvThrows = false } = {}) {
  const kv = { puts: [], async put(k, v, o) { if (kvThrows) throw new Error("kv down"); this.puts.push({ k, v: JSON.parse(v), o }); } };
  const doStub = { async fetch(u, init) {
    const p = new URL(u).pathname;
    if (p === "/reserve") return Response.json({ allowed: true, reservation_id: "r1", used: 0 });
    if (p === "/reconcile") return Response.json({ settled: 0 });
    if (p === "/idem-claim") return Response.json({ status: "claimed" });
    return Response.json({ ok: true });
  } };
  return {
    kv,
    env: {
      AUTH: { async validateToken(aud, tok) { return tok === "bad" ? { valid: false } : { valid: true, claims: { sub: tok } }; } },
      USAGE_DO: { idFromName: () => "id", get: () => doStub },
      USAGE_KV: kv,
      AZURE_FOUNDRY_RESOURCE_ENDPOINT: "https://mock.invalid", AZURE_AI_API_KEY: "x", AZURE_AI_MODEL_DEPLOYMENT: "mock",
      ...extra
    }
  };
}
const ON = { ROUTE_SAMPLE_RATE: "1", ROUTE_SAMPLE_TTL_DAYS: "90",
  ROUTE_SAMPLE_SUBJECTS: "access:thomas@test.invalid, wimse://identity.anthropic.com/org/org_01CJLTAeqkSztVpzmPfuVoxh/agent/*" };
const SECRETISH = "Mail max@beispiel.de, Tel. 0170 1234567, IBAN DE89 3704 0044 0532 0130 00, api_key=abc123SECRET, Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ4In0.c2lnbmF0dXJlMTIz, Pfad C:\\Carpuncle Cloud\\Lana KI\\env\\tokenplus.env, Link https://x.example.org/a?token=zzz und Hash 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 sowie Donaudampfschifffahrtsgesellschaftskapitaensmuetze, Schluessel ~/.ssh/id_ed25519, Doku C:\\Carpuncle Cloud\\Lana KI\\README.md";
function req(sub, domain, user = "Wie debugge ich meinen Worker? " + SECRETISH) {
  const h = { Authorization: "Bearer " + sub, "Content-Type": "application/json" };
  if (domain !== undefined) h["x-lana-sample-domain"] = domain;
  return new Request("https://lana-ai-router.internal/route", { method: "POST", headers: h,
    body: JSON.stringify({ messages: [{ role: "system", content: "SYSTEMPROMPT-GEHEIM" }, { role: "user", content: user }], max_tokens: 50 }) });
}
async function run(worker, r, extra, opts) {
  const { env, kv } = makeEnv(extra, opts);
  const waits = [];
  const res = await worker.fetch(r, env, { waitUntil: (p) => waits.push(p) });
  await Promise.all(waits);
  return { status: res.status, body: await res.json(), puts: kv.puts };
}
const results = [];
async function t(name, fn) { try { await fn(); results.push(["PASS", name]); } catch (e) { results.push(["FAIL", name, e.message]); } }

await t("T1 ops + access-Subject -> genau 1 Probe, TTL 90 Tage", async () => {
  const r = await run(neu, req("access:thomas@test.invalid", "ops"), ON);
  assert.equal(r.status, 200); assert.equal(r.puts.length, 1);
  assert.match(r.puts[0].k, /^rs:v1:\d{4}-\d{2}-\d{2}:[0-9a-f]{32}$/);
  assert.equal(r.puts[0].o.expirationTtl, 90 * 86400);
});
await t("T2 Schwaerzung: keine E-Mail/Telefon/IBAN/Schluessel/JWT/Pfad/Query/Hash im Text", async () => {
  const v = (await run(neu, req("access:thomas@test.invalid", "ops"), ON)).puts[0].v;
  for (const bad of ["max@beispiel.de", "0170 1234567", "DE89 3704", "abc123SECRET", "eyJhbGci", "tokenplus.env", "token=zzz", "9f86d081884c7d65", "id_ed25519"]) assert.ok(!v.text.includes(bad), "enthaelt " + bad);
  assert.ok(v.text.includes("Lana KI\\README.md"), "normaler Projektpfad faelschlich geschwaerzt");
  assert.ok(v.text.includes("Wie debugge ich meinen Worker?"));
  assert.ok(v.text.includes("Donaudampfschifffahrtsgesellschaftskapitaensmuetze"), "langes Wort faelschlich geschwaerzt");
  assert.equal(v.redacted, true);
});
await t("T3 Kein Systemprompt, keine Modellantwort, kein Klartext-Subject in der Probe", async () => {
  const v = JSON.stringify((await run(neu, req("access:thomas@test.invalid", "ops"), ON)).puts[0]);
  for (const bad of ["SYSTEMPROMPT-GEHEIM", "Antwort", "thomas@test.invalid"]) assert.ok(!v.includes(bad), "enthaelt " + bad);
});
await t("T4 Header game -> keine Probe", async () => assert.equal((await run(neu, req("access:thomas@test.invalid", "game"), ON)).puts.length, 0));
await t("T5 Header fehlt -> keine Probe", async () => assert.equal((await run(neu, req("access:thomas@test.invalid", undefined), ON)).puts.length, 0));
await t("T6 Subject nicht auf Positivliste -> keine Probe", async () => assert.equal((await run(neu, req("access:fremd@test.invalid", "ops"), ON)).puts.length, 0));
await t("T7 Agenten-Praefix passt -> Probe mit sub_kind agent", async () => {
  const r = await run(neu, req("wimse://identity.anthropic.com/org/org_01CJLTAeqkSztVpzmPfuVoxh/agent/agent_abc", "ops"), ON);
  assert.equal(r.puts.length, 1); assert.equal(r.puts[0].v.sub_kind, "agent");
});
await t("T8 Fremde Org mit aehnlichem Praefix -> keine Probe", async () => assert.equal((await run(neu, req("wimse://identity.anthropic.com/org/org_ANDERE/agent/x", "ops"), ON)).puts.length, 0));
await t("T9 ROUTE_SAMPLE_RATE fehlt -> aus", async () => assert.equal((await run(neu, req("access:thomas@test.invalid", "ops"), { ROUTE_SAMPLE_SUBJECTS: ON.ROUTE_SAMPLE_SUBJECTS })).puts.length, 0));
await t("T10 ROUTE_SAMPLE_RATE=0 (Not-Aus) -> keine Probe", async () => assert.equal((await run(neu, req("access:thomas@test.invalid", "ops"), { ...ON, ROUTE_SAMPLE_RATE: "0" })).puts.length, 0));
await t("T11 KV-Fehler -> Antwort unveraendert 200", async () => {
  const a = await run(neu, req("access:thomas@test.invalid", "ops"), ON, { kvThrows: true });
  const b = await run(orig, req("access:thomas@test.invalid", "ops"), ON);
  assert.equal(a.status, 200); assert.deepEqual(a.body, b.body);
});
await t("T12 Antwort identisch zum alten Router (ops, game, ohne Header)", async () => {
  for (const d of ["ops", "game", undefined]) {
    const a = await run(neu, req("access:thomas@test.invalid", d), ON), b = await run(orig, req("access:thomas@test.invalid", d), ON);
    assert.equal(a.status, b.status); assert.deepEqual(a.body, b.body);
  }
});
await t("T13 Ungueltiges Token -> 401 wie bisher, keine Probe", async () => {
  const a = await run(neu, req("bad", "ops"), ON), b = await run(orig, req("bad", "ops"), ON);
  assert.equal(a.status, 401); assert.deepEqual(a.body, b.body); assert.equal(a.puts.length, 0);
});
await t("T14 /health zeigt route_sampling ohne Inhalte, alte Felder unveraendert", async () => {
  const { env } = makeEnv(ON);
  const a = await (await neu.fetch(new Request("https://x/health"), env, {})).json();
  const b = await (await orig.fetch(new Request("https://x/health"), env, {})).json();
  assert.deepEqual(a.route_sampling, { enabled: true, rate: 1, subjects_count: 2, ttl_days: 90, header: "x-lana-sample-domain" });
  const { route_sampling, ...rest } = a; assert.deepEqual(rest, b);
});
await t("T15 Gleiche Anfrage -> gleicher Schluessel (Dedupe)", async () => {
  const a = await run(neu, req("access:thomas@test.invalid", "ops"), ON), b = await run(neu, req("access:thomas@test.invalid", "ops"), ON);
  assert.equal(a.puts[0].k, b.puts[0].k);
});
await t("T16 Ohne ctx (alter Aufrufweg) -> kein Absturz, keine Probe", async () => {
  const { env, kv } = makeEnv(ON);
  const res = await neu.fetch(req("access:thomas@test.invalid", "ops"), env);
  assert.equal(res.status, 200); assert.equal(kv.puts.length, 0);
});
await t("T17 Fehler-Strings der Provider werden auf Codes reduziert", async () => {
  const saved = globalThis.fetch;
  globalThis.fetch = async () => new Response(JSON.stringify({ error: { message: "Bad key sk-live-123 for max@beispiel.de" } }), { status: 401 });
  try {
    const r = await run(neu, req("access:thomas@test.invalid", "ops"), ON);
    assert.equal(r.status, 502); assert.equal(r.puts.length, 1);
    const s = JSON.stringify(r.puts[0].v.attempts);
    assert.ok(!s.includes("sk-live") && !s.includes("beispiel"), s);
  } finally { globalThis.fetch = saved; }
});
for (const r of results) console.log(r.join(" | "));
const fails = results.filter((r) => r[0] === "FAIL").length;
console.log(`ERGEBNIS: ${results.length - fails}/${results.length} PASS`);
process.exit(fails ? 1 : 0);
