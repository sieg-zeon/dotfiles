// 画像を Gemini のバッチ API（半額）で作る。使い方は ../SKILL.md。手元に保存するだけで、アップロードはしない
const fs = require("fs");
const path = require("path");
// .env と node_modules があるフォルダ。複数あるときは「:」で区切り、前から順に探す
const PROJECTS = (process.env.IMAGE_BATCH_PROJECT || ".").split(":").filter(Boolean).map((d) => path.resolve(d));
const MODEL = "gemini-nano-banana-3";
const USD = 0.0168; // バッチの 1 枚（1024px）。2026-12-31 に確認
const CHUNK = 20; // 結果に画像の本体が入るので、1 回で大きくしすぎない

const load = (name) => {
  const dir = PROJECTS.map((d) => path.join(d, "node_modules", name)).find((d) => fs.existsSync(d));
  if (!dir) throw Error(`${name} が ${PROJECTS.join("、")} にない。IMAGE_BATCH_PROJECT で入っているフォルダを渡す`);
  return require(dir);
};
let key = "";
const client = () => {
  const inFile = PROJECTS.map((d) => path.join(d, ".env")).filter((f) => fs.existsSync(f))
    .map((f) => fs.readFileSync(f, "utf8").match(/^GEMINI_API_KEY=(.*)$/m)?.[1].trim().replace(/^["']|["']$/g, "")).find(Boolean);
  key = process.env.GEMINI_API_KEY || inFile || "";
  if (!key) throw Error("GEMINI_API_KEY が見つからない。環境変数か、IMAGE_BATCH_PROJECT の .env に置く");
  return new (load("@google/genai").GoogleGenAI)({ apiKey: key });
};
const jobs = () => (fs.existsSync("jobs") ? fs.readdirSync("jobs").filter((f) => f.endsWith(".json")) : []).map((f) => ({ file: `jobs/${f}`, ...JSON.parse(fs.readFileSync(`jobs/${f}`, "utf8")) }));
const isOpen = (j) => !j.done && !j.failed;

const scenes = () => {
  if (!fs.existsSync("scenes.txt")) throw Error("このフォルダに scenes.txt がない");
  const rows = fs.readFileSync("scenes.txt", "utf8").split("\n").filter((l) => l.trim()).map((l, n) => {
    const at = l.indexOf("|"), id = l.slice(0, at).trim(), prompt = l.slice(at + 1).trim();
    if (at < 1 || !prompt || !/^[\p{L}\p{N}][\p{L}\p{N} '._-]*$/u.test(id)) throw Error(`scenes.txt の ${n + 1} 行目の形が違う（名前|指示文）`);
    return { id, prompt };
  });
  const seen = new Set();
  for (const { id } of rows) if (seen.has(id.toLowerCase())) throw Error(`名前が重なっている: ${id}`); else seen.add(id.toLowerCase());
  return rows;
};
// 送ったことがなく、画像もまだない行だけを返す
const pending = () => {
  const sent = new Set(jobs().filter((j) => !j.failed).flatMap((j) => j.ids.filter((id) => !(j.bad ?? []).some((b) => b.id === id)).map(String)));
  return scenes().filter(({ id }) => !sent.has(id) && !fs.existsSync(`img/${id}.raw`));
};
const style = () => (fs.existsSync("style.txt") ? fs.readFileSync("style.txt", "utf8").trim() : "");

const plan = () => {
  const p = pending();
  console.log(`全部で ${scenes().length} 枚、まだ送っていない ${p.length} 枚、費用の見込み ${(p.length * USD).toFixed(2)} ドル`);
  console.log(`画風の共通文: ${fs.existsSync("style.txt") ? "style.txt" : "なし"}`);
  p.slice(0, 5).forEach((x) => console.log(`- ${x.id}: ${x.prompt.slice(0, 100)}`));
};
const submit = async (n) => {
  if (!(n > 0)) throw Error("送る枚数を付ける。例: submit 3");
  const list = pending().slice(0, n), ai = client();
  fs.mkdirSync("jobs", { recursive: true });
  fs.mkdirSync("img", { recursive: true });
  for (let k = 0; k < list.length; k += CHUNK) {
    const part = list.slice(k, k + CHUNK).map((x) => ({ id: x.id, text: `${x.prompt} ${style()}`.trim() }));
    const b = await ai.batches.create({
      model: MODEL,
      src: { inlinedRequests: part.map((x) => ({ contents: [{ role: "user", parts: [{ text: x.text }] }], config: { imageConfig: { aspectRatio: "1:1" }, thinkingConfig: { includeThoughts: false, thinkingLevel: "MINIMAL" } } })) },
      config: { displayName: "image-batch" },
    });
    fs.writeFileSync(`jobs/${Date.now()}.json`, JSON.stringify({ name: b.name, ids: part.map((x) => x.id), at: new Date().toISOString() }));
    for (const x of part) fs.writeFileSync(`img/${x.id}.txt`, x.text);
    console.log("送った", part.length, "枚", b.name);
  }
  console.log(`合計 ${list.length} 枚、費用の見込み ${(list.length * USD).toFixed(2)} ドル`);
};
const receive = async (ai, { file, ...job }) => {
  const b = await ai.batches.get({ name: job.name });
  if (/FAILED|CANCELLED|EXPIRED/.test(b.state)) {
    fs.writeFileSync(file, JSON.stringify({ ...job, failed: b.state }));
    return console.log("失敗", b.state, JSON.stringify(b.error ?? ""), "もう一度 submit できる");
  }
  if (b.state !== "JOB_STATE_SUCCEEDED") return;
  const res = b.dest?.inlinedResponses ?? [], bad = [];
  // SDK 1.28.0 は目印を返さないので、送った順番で対応させる。件数が違えば取り違えるので止める
  if (res.length !== job.ids.length) throw Error(`件数が違う（送った ${job.ids.length}、届いた ${res.length}）`);
  res.forEach((r, k) => {
    const id = String(job.ids[k]), cand = r.response?.candidates?.[0], img = cand?.content?.parts?.find((p) => p.inlineData?.data);
    if (img) fs.writeFileSync(`img/${id}.raw`, Buffer.from(img.inlineData.data, "base64"));
    else bad.push({ id, why: r.error?.message ?? cand?.finishReason ?? "画像なし" });
  });
  fs.writeFileSync(file, JSON.stringify({ ...job, done: new Date().toISOString(), bad }));
  console.log(`届いた ${res.length - bad.length} / ${res.length} 枚`, bad.length ? bad : "");
};
const wait = async (min) => {
  const end = Date.now() + (min || 30) * 60000, ai = client();
  for (;;) {
    for (const j of jobs().filter(isOpen)) await receive(ai, j);
    const left = jobs().filter(isOpen).length;
    if (!left) return console.log("受け取りは全部済んだ");
    if (Date.now() > end) return console.log(`まだ ${left} 件が処理中。もう一度 wait を実行する`);
    await new Promise((r) => setTimeout(r, 20000));
  }
};
const sheet = async () => {
  const sharp = load("sharp"), S = 300, T = 30, C = 5, P = 25;
  sharp.concurrency(2);
  const L = scenes().filter((x) => fs.existsSync(`img/${x.id}.raw`));
  const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
  for (let p = 0; p < L.length; p += P) {
    const pg = L.slice(p, p + P), parts = [];
    for (const [i, x] of pg.entries()) {
      const left = (i % C) * S, top = Math.floor(i / C) * (S + T);
      parts.push({ input: await sharp(`img/${x.id}.raw`).resize(S - 6, S - 6).toBuffer(), left, top: top + T });
      parts.push({ input: Buffer.from(`<svg width="${S}" height="${T}"><text x="4" y="21" font-family="Hiragino Sans" font-size="17" font-weight="bold">${esc(x.id.slice(0, 28))}</text></svg>`), left, top });
    }
    const out = `sheet-${p / P + 1}.jpg`;
    await sharp({ create: { width: S * C, height: Math.ceil(pg.length / C) * (S + T), channels: 3, background: "#fff" } }).composite(parts).jpeg({ quality: 82 }).toFile(out);
    console.log(out, pg.length, "枚");
  }
};

const [cmd, arg] = process.argv.slice(2);
const run = { plan, submit: () => submit(Number(arg)), wait: () => wait(Number(arg)), sheet }[cmd];
if (!run) { console.log("使い方: node batch.cjs plan | submit <枚数> | wait <分> | sheet"); process.exit(1); }
Promise.resolve().then(run).then(() => process.exit(0), (e) => {
  const m = String(e?.message ?? e);
  console.log("失敗", (key ? m.split(key).join("[key]") : m).slice(0, 400));
  process.exit(1);
});
