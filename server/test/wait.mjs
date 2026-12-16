// node test/wait.mjs: /v1/wait answers "ok" after `s` seconds, capped at 5.
import worker from "../src/index.js";

async function timed(q) {
  const t0 = Date.now();
  const res = await worker.fetch(new Request("https://x/v1/wait" + q), {});
  return [res.status, (await res.text()).trim(), (Date.now() - t0) / 1000];
}
const cases = [["?s=1", 1], ["?s=0", 0], ["", 0], ["?s=abc", 0], ["?s=-3", 0], ["?s=9", 5], ["?s=2.5", 2.5]];
let bad = 0;
for (const [q, want] of cases) {
  const [st, body, secs] = await timed(q);
  const ok = st === 200 && body === "ok" && Math.abs(secs - want) < 0.3;
  if (!ok) bad++;
  console.log(`${ok ? "ok  " : "FAIL"} /v1/wait${q}: ${st} ${body} after ${secs.toFixed(2)} s (want ${want} s)`);
}
const post = await worker.fetch(new Request("https://x/v1/wait?s=1", { method: "POST" }), {});
console.log(`${post.status === 404 ? "ok  " : "FAIL"} POST /v1/wait: ${post.status}`);
if (post.status !== 404) bad++;
process.exit(bad ? 1 : 0);
