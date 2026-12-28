// Telemetri kayıtlarının teknik raporu (game/telemetry.gd'nin yazdığı JSONL).
//
//   node tools/telemetry/perf_report.js                 tools/telemetry/logs/ altındaki her şey
//   node tools/telemetry/perf_report.js dosya.jsonl …   yalnız verilenler
//   node tools/telemetry/perf_report.js --son 5         en yeni 5 oturum
//   node tools/telemetry/perf_report.js --cihaz pixel   yalnız bu cihaz (kimlik ya da adın parçası)
//   node tools/telemetry/perf_report.js --ozet          yalnız cihaz özeti
//
// Oturum başına: cihaz/GPU, ekran ekran kare süresi ve nereye gittiği (sim,
// 3B sahne, arayüz, kayıt, çizim CPU/GPU), en kötü pencereler, takılmalar ve
// sebepleri, bellek eğilimi (sızıntı şüphesi), simülasyonun hıza yetişip
// yetişmediği, hatalar, yarıda biten önceki oturum.

const fs = require("fs");
const path = require("path");

const args = process.argv.slice(2);
let last = 0;
let only = "";
let summaryOnly = false;
const files = [];
for (let i = 0; i < args.length; i++) {
  if (args[i] === "--son") last = parseInt(args[++i], 10) || 1;
  else if (args[i] === "--cihaz") only = (args[++i] || "").toLowerCase();
  else if (args[i] === "--ozet") summaryOnly = true;
  else files.push(args[i]);
}
if (!files.length) {
  const dir = path.join(__dirname, "logs");
  if (!fs.existsSync(dir)) {
    console.error(`kayıt yok: ${dir} (önce: node tools/telemetry/pull.js)`);
    process.exit(1);
  }
  let all = fs.readdirSync(dir).filter(f => f.endsWith(".jsonl"))
    .map(f => path.join(dir, f)).sort((a, b) => fs.statSync(a).mtimeMs - fs.statSync(b).mtimeMs);
  files.push(...all);
}

const B = s => `\x1b[1m${s}\x1b[0m`;
const Y = s => `\x1b[33m${s}\x1b[0m`;
const R = s => `\x1b[31m${s}\x1b[0m`;
const D = s => `\x1b[2m${s}\x1b[0m`;
const f1 = v => (v == null || isNaN(v) ? "-" : Number(v).toFixed(1));
const pad = (s, n) => String(s).padEnd(n);
const padl = (s, n) => String(s).padStart(n);
const SECTIONS = ["sim", "view", "ui", "save", "render_cpu", "render_gpu"];
const SEC_NAME = { sim: "sim", view: "3B", ui: "arayüz", save: "kayıt", render_cpu: "çizim-cpu", render_gpu: "çizim-gpu" };

function read(file) {
  const out = [];
  for (const line of fs.readFileSync(file, "utf8").split("\n")) {
    if (!line.trim()) continue;
    try { out.push(JSON.parse(line)); } catch { /* yarım son satır */ }
  }
  return out;
}

// Pencerenin baskın ekranı (en çok kare).
function mainScreen(p) {
  let best = "?", n = -1;
  for (const [k, v] of Object.entries(p.screens || {})) if (v > n) { best = k; n = v; }
  return best;
}

// Sunucu dosya adının başına cihaz kimliğini koyar: "<kimlik>-<tarih>-b<build>.jsonl".
const deviceOf = file => path.basename(file).split("-")[0];

// Cihaz bilgisi: ad (testçinin verdiği, en son), model (web'de userAgentData),
// GPU (web'de WebGL'in gizlemediği adı, yoksa motorun verdiği).
function deviceInfo(ev) {
  const ses = ev.find(e => e.ev === "session") || {};
  const info = { name: ses.name || "", model: ses.model && ses.model !== "GenericDevice" ? ses.model : "",
    gpu: (ses.webgl || "").split(" | ").pop() || ses.gpu || "", os: ses.os || "", mobile: !!ses.mobile };
  for (const e of ev.filter(e => e.ev === "device")) {
    if (e.name) info.name = e.name;
    if (e.model) info.model = e.model;
    if (e.platform) info.os = `${e.platform} ${e.platform_version || ""}`.trim();
  }
  return info;
}

const devices = {};
// Build başına: bilgi paneli ekranlarında (info:*) arayüz süresi ve adlı parça
// ölçümleri (telemetry.part). Bir değişikliğin öncesi/sonrası buradan okunur.
const builds = {};
// Cihaz başına ağ (3B model) üretim süreleri: "ag:<ad>" parçaları
// (ModuleArt.on_build). Her ağ oturumda bir kez üretilir; n = kaç oturumda.
const meshes = {};

function collectMeshes(id, dev, ev) {
  for (const p of ev.filter(e => e.ev === "perf")) {
    for (const [k, v] of Object.entries(p.parts || {})) {
      if (!k.startsWith("ag:")) continue;
      const d = meshes[id] || (meshes[id] = { info: dev, parts: {} });
      const g = d.parts[k.slice(3)] || (d.parts[k.slice(3)] = { n: 0, sum: 0, max: 0 });
      g.n += v.n; g.sum += v.avg * v.n; g.max = Math.max(g.max, v.max);
    }
  }
}

function collectBuild(ev) {
  const ses = ev.find(e => e.ev === "session") || {};
  const b = builds[ses.build || 0] || (builds[ses.build || 0] = { info: { frames: 0, ui: 0, ms: 0 }, parts: {}, counts: {} });
  for (const p of ev.filter(e => e.ev === "perf")) {
    if (mainScreen(p).startsWith("info:")) {
      b.info.frames += p.frames; b.info.ui += (p.ui_avg || 0) * p.frames; b.info.ms += p.ms_avg * p.frames;
    }
    for (const [k, v] of Object.entries(p.parts || {})) {
      if (k.startsWith("ag:")) continue;    // ağ üretimi: cihaz başına ayrı tablo
      const g = b.parts[k] || (b.parts[k] = { n: 0, sum: 0, max: 0 });
      g.n += v.n; g.sum += v.avg * v.n; g.max = Math.max(g.max, v.max);
    }
    for (const [k, v] of Object.entries(p.counts || {})) b.counts[k] = (b.counts[k] || 0) + v;
  }
}

function report(file) {
  const ev = read(file);
  const ses = ev.find(e => e.ev === "session") || {};
  const dev = deviceInfo(ev);
  const id = deviceOf(file);
  collect(id, dev, ev);
  collectBuild(ev);
  collectMeshes(id, dev, ev);
  if (summaryOnly) return;
  const perf = ev.filter(e => e.ev === "perf");
  const spikes = ev.filter(e => e.ev === "spike");
  const errors = ev.filter(e => e.ev === "error");
  const prev = ev.filter(e => e.ev === "prev_open");
  const ended = ev.some(e => e.ev === "end");
  const dur = ev.length ? ev[ev.length - 1].t : 0;

  console.log("\n" + B(path.basename(file)) + `  ${B(dev.name || "(adsız)")}` +
    (dev.model ? ` · ${dev.model}` : "") + (dev.gpu ? ` · ${dev.gpu}` : ""));
  console.log(`  build ${ses.build} (${ses.commit}) · ${ses.os}${ses.mobile ? " · MOBİL" : ""} · ${ses.model || ""}`);
  console.log(`  GPU ${ses.gpu} (${ses.gpu_vendor}, ${ses.gpu_api}) · CPU ${ses.cpu} ×${ses.cores}` +
    (ses.device_mem_gb ? ` · RAM ~${ses.device_mem_gb} GB` : ""));
  console.log(`  ekran ${ses.screen} ×${ses.screen_scale} · pencere ${ses.window}` + (ses.ua ? D(`\n  ${ses.ua}`) : ""));
  console.log(`  süre ${(dur / 60).toFixed(1)} dk · ${perf.length} pencere · ` +
    (ended ? "temiz kapandı" : Y("kapanış kaydı yok (sekme kapandı ya da çöktü)")));
  for (const p of prev) {
    console.log(R(`  ! önceki oturum yarıda bitti: ${p.file}`) +
      ` son ${f1(p.fps)} fps, bellek ${f1(p.mem && p.mem.static)} MB, ekran ${JSON.stringify(p.screens)}`);
  }
  // Aşamalı ölçümler: açılış, "Devam et", haritanın açılışı.
  for (const s of ev.filter(e => e.ev === "stages")) {
    const extra = ["sayfa_ms", "motor_ms", "kacinci"].filter(k => s[k] != null).map(k => `${k} ${s[k]}`).join(" · ");
    console.log(`  ${B("aşamalar: " + s.name)} t=${f1(s.t)}s toplam ${B(f1(s.total) + " ms")}` + (extra ? D(`  (${extra})`) : ""));
    const rows = Object.entries(s.ms || {}).filter(([, v]) => v >= 1).sort((a, b) => b[1] - a[1])
      .map(([k, v]) => `${k} ${f1(v)}` + ((s.draw || {})[k] >= 1 ? D(` (çizim ${f1(s.draw[k])})`) : ""));
    console.log(`    ${rows.join("  ")}`);
  }
  if (!perf.length) return;

  // Genel
  const frames = perf.reduce((a, p) => a + p.frames, 0);
  const msAll = perf.reduce((a, p) => a + p.ms_avg * p.frames, 0) / frames;
  const p95s = perf.map(p => p.ms_p95).sort((a, b) => a - b);
  const worst = Math.max(...perf.map(p => p.ms_max));
  console.log(`  ortalama ${B(f1(1000 / msAll) + " fps")} (${f1(msAll)} ms) · pencerelerin p95'i medyan ${f1(p95s[p95s.length >> 1])} ms` +
    ` · en kötü kare ${f1(worst)} ms`);

  // Ekran ekran: kare süresi nereye gidiyor
  const by = {};
  for (const p of perf) {
    const s = mainScreen(p);
    const g = by[s] || (by[s] = { n: 0, frames: 0, ms: 0, p95: 0, sec: {}, draws: 0 });
    g.n++; g.frames += p.frames; g.ms += p.ms_avg * p.frames; g.p95 += p.ms_p95; g.draws += p.draws_avg;
    for (const k of SECTIONS) g.sec[k] = (g.sec[k] || 0) + (p[k + "_avg"] || 0) * p.frames;
  }
  console.log(`  ${pad("ekran", 16)}${padl("pnc", 4)}${padl("fps", 7)}${padl("p95ms", 7)}` +
    SECTIONS.map(k => padl(SEC_NAME[k], 10)).join("") + padl("çağrı", 7));
  for (const [s, g] of Object.entries(by).sort((a, b) => b[1].frames - a[1].frames)) {
    const ms = g.ms / g.frames;
    const row = `  ${pad(s, 16)}${padl(g.n, 4)}${padl(f1(1000 / ms), 7)}${padl(f1(g.p95 / g.n), 7)}` +
      SECTIONS.map(k => padl(f1(g.sec[k] / g.frames), 10)).join("") + padl(f1(g.draws / g.n), 7);
    console.log(g.p95 / g.n > 33.3 ? Y(row) : row);
  }
  console.log(D("  (bölümler kare başına ortalama ms; çizim süreleri motorun ölçtüğü bir önceki kare; web'de GPU çoğu zaman 0)"));

  // En kötü pencereler
  const bad = perf.filter(p => p.ms_p95 > 33.3).sort((a, b) => b.ms_p95 - a.ms_p95).slice(0, 5);
  if (bad.length) {
    console.log(`  en ağır pencereler (p95 > 33 ms):`);
    for (const p of bad) {
      const top = SECTIONS.map(k => [k, p[k + "_avg"] || 0]).sort((a, b) => b[1] - a[1])[0];
      const c = p.ctx || {};
      console.log(`    t=${f1(p.t)}s ${pad(mainScreen(p), 14)} p95 ${f1(p.ms_p95)} ms, max ${f1(p.ms_max)} · en büyük: ${SEC_NAME[top[0]]} ${f1(top[1])} ms` +
        D(` · hız ${c.speed} modül ${c.modules} gemi ${c.ships} kamera ${c.dist} çağrı ${f1(p.draws_avg)} tavan ${c.max_fps}`));
    }
  }

  // Takılmalar
  const real = spikes.filter(s => !s.startup);
  const cut = perf.reduce((a, p) => a + Math.max(0, (p.spikes || 0)), 0);
  if (spikes.length) {
    const cause = {};
    for (const s of real) {
      const top = SECTIONS.map(k => [k, s[k] || 0]).sort((a, b) => b[1] - a[1])[0];
      const known = SECTIONS.reduce((a, k) => a + (s[k] || 0), 0);
      // Bölümler kareyi açıklamıyorsa (yarıdan azı): motor içi (fizik, GC yok; çoğu zaman
      // gölgelendirici derleme, doku yükleme ya da tarayıcının kendi durması).
      // "çizim": frame_pre_draw..post_draw (build 266+); ilk çizimde gölgelendirici
      // derleme ve ağ/doku yükleme buradadır.
      const why = (s.draw || 0) >= s.ms / 2 ? "çizim" : known < s.ms / 2 ? "açıklanmayan" : SEC_NAME[top[0]];
      const k = `${s.screen} · ${why}`;
      const g = cause[k] || (cause[k] = { n: 0, max: 0 });
      g.n++; g.max = Math.max(g.max, s.ms);
    }
    console.log(`  takılma (≥100 ms): ${real.length} kare` + D(` (+${spikes.length - real.length} açılışta; pencere sayacında toplam ${cut})`));
    for (const [k, g] of Object.entries(cause).sort((a, b) => b[1].n - a[1].n).slice(0, 8))
      console.log(`    ${padl(g.n, 4)} × ${pad(k, 34)} en uzun ${f1(g.max)} ms`);
  }

  // Bellek
  const mem = perf.map(p => p.mem || {});
  const first = mem[0], lastm = mem[mem.length - 1];
  const hours = Math.max((perf[perf.length - 1].t - perf[0].t) / 3600, 1e-6);
  const grow = (lastm.static - first.static) / hours;
  const maxStatic = Math.max(...mem.map(m => m.static || 0));
  let line = `  bellek: motor ${f1(first.static)} → ${f1(lastm.static)} MB (en çok ${f1(maxStatic)}), ` +
    `video ${f1(first.video)} → ${f1(lastm.video)} MB, düğüm ${first.nodes} → ${lastm.nodes}, yetim ${lastm.orphans}`;
  if (lastm.js_heap != null) line += `, JS yığını ${f1(lastm.js_heap)}/${f1(lastm.js_limit)} MB`;
  console.log(line);
  if (hours > 0.1 && grow > 20) console.log(Y(`    bellek saatte ~${f1(grow)} MB büyüyor: sızıntı şüphesi`));
  if (lastm.orphans > (first.orphans || 0) + 50) console.log(Y(`    yetim düğüm artıyor (${first.orphans} → ${lastm.orphans}): serbest bırakılmayan düğüm`));

  // Simülasyon hıza yetişiyor mu
  const runs = perf.filter(p => p.ctx && p.ctx.speed > 0);
  if (runs.length) {
    let behind = 0;
    for (let i = 1; i < perf.length; i++) {
      const p = perf[i], c = p.ctx || {};
      if (!c.speed) continue;
      const secs = p.t - perf[i - 1].t;
      if (secs > 0 && p.steps < c.speed * secs * 0.9) behind++;
    }
    if (behind) console.log(Y(`  simülasyon ${behind}/${runs.length} pencerede hedef hızın %90'ına yetişemedi`));
  }

  // Hatalar
  if (errors.length) {
    const g = {};
    for (const e of errors) {
      const k = `${e.kind}: ${e.msg}${e.at ? "  @" + e.at : ""}`;
      g[k] = (g[k] || 0) + (e.n || 1);
    }
    console.log(R(`  hatalar (${errors.length} satır):`));
    for (const [k, n] of Object.entries(g).sort((a, b) => b[1] - a[1]).slice(0, 12))
      console.log(`    ${padl(n, 4)} × ${k}`);
  }
}

// Cihaz başına toplam: oturum, süre, ortalama fps, en kötü ekran, takılma, çökme, hata.
function collect(id, dev, ev) {
  const d = devices[id] || (devices[id] = { info: dev, ses: 0, secs: 0, frames: 0, ms: 0, spikes: 0,
    abrupt: 0, errors: 0, gl_lost: 0, screens: {}, build: 0, mem: 0 });
  d.info = dev.name || dev.model ? dev : d.info;
  d.ses++;
  const perf = ev.filter(e => e.ev === "perf");
  d.secs += ev.length ? ev[ev.length - 1].t : 0;
  for (const p of perf) {
    d.frames += p.frames; d.ms += p.ms_avg * p.frames;
    const s = mainScreen(p);
    const g = d.screens[s] || (d.screens[s] = { frames: 0, ms: 0 });
    g.frames += p.frames; g.ms += p.ms_avg * p.frames;
    d.mem = Math.max(d.mem, (p.mem || {}).static || 0);
  }
  d.spikes += ev.filter(e => e.ev === "spike" && !e.startup).length;
  d.abrupt += ev.filter(e => e.ev === "prev_open").length;
  const errs = ev.filter(e => e.ev === "error");
  d.errors += errs.reduce((a, e) => a + (e.n || 1), 0);
  d.gl_lost += errs.filter(e => String(e.msg).includes("webglcontextlost")).length;
  const ses = ev.find(e => e.ev === "session") || {};
  d.build = Math.max(d.build, ses.build || 0);
}

// --cihaz: kimlik, ad ya da modelin parçası. --son N süzgeçten SONRA en yeni N oturum.
function matches(f) {
  if (!only) return true;
  const dev = deviceInfo(read(f));
  return [deviceOf(f), dev.name, dev.model].some(v => v.toLowerCase().includes(only));
}
let list = files.filter(matches);
if (last) list = list.slice(-last);
for (const f of list) report(f);

const ids = Object.keys(devices);
if (ids.length) {
  console.log("\n" + B("Cihazlar"));
  console.log(`  ${pad("kimlik", 14)}${pad("ad", 22)}${pad("model / GPU", 44)}${padl("oturum", 7)}${padl("dk", 6)}` +
    `${padl("fps", 7)}  ${pad("en yavaş ekran", 22)}${padl("takılma", 8)}${padl("çökme", 6)}${padl("hata", 6)}${padl("MB", 6)}${padl("build", 6)}`);
  for (const id of ids.sort((a, b) => devices[b].ses - devices[a].ses)) {
    const d = devices[id];
    const fps = d.frames ? 1000 / (d.ms / d.frames) : 0;
    let slow = "-", slowFps = Infinity;
    for (const [k, g] of Object.entries(d.screens)) {
      if (g.frames < 300) continue;    // birkaç kare: anlamlı değil
      const f = 1000 / (g.ms / g.frames);
      if (f < slowFps) { slowFps = f; slow = `${k} ${f1(f)}`; }
    }
    const what = [d.info.model, d.info.gpu].filter(Boolean).join(" / ").slice(0, 42) || d.info.os;
    const row = `  ${pad(id, 14)}${pad((d.info.name || "(adsız)").slice(0, 21), 22)}${pad(what, 44)}${padl(d.ses, 7)}` +
      `${padl(f1(d.secs / 60), 6)}${padl(f1(fps), 7)}  ${pad(slow, 22)}${padl(d.spikes, 8)}${padl(d.abrupt, 6)}` +
      `${padl(d.errors, 6)}${padl(f1(d.mem), 6)}${padl(d.build, 6)}`;
    console.log(d.abrupt || d.gl_lost || fps && fps < 30 ? Y(row) : row);
    if (d.gl_lost) console.log(R(`      WebGL bağlamı ${d.gl_lost} kez kayboldu (GPU çöktü ya da sürücü sıfırlandı)`));
  }
  console.log(D("  çökme: kapanmadan biten önceki oturum (sekmeyi kapatmak da sayılabilir; sık ise bak)"));
}

// Ağ üretimi: hangi model ilk istendiğinde kaç ms tutuyor (cihaz başına).
// Tek ağ bölünemez: en kötü süre, o ağın kare içinde yol açtığı takılmadır.
const mids = Object.keys(meshes);
if (mids.length) {
  console.log("\n" + B("Ağ üretimi (ilk istendiğinde, ms)"));
  for (const id of mids) {
    const d = meshes[id];
    const all = Object.entries(d.parts);
    const one = v => v.sum / v.n;
    const total = all.reduce((s, [, v]) => s + one(v), 0);
    const over = ms => all.filter(([, v]) => v.max >= ms).length;
    console.log(`  ${B(d.info.name || id)}${d.info.model ? " · " + d.info.model : ""}: ${all.length} ağ, oturum başına toplam ` +
      `${f1(total)} ms · 8 ms üstü ${over(8)} · 16 ms üstü ${over(16)} · 50 ms üstü ${over(50)}`);
    const top = all.sort((x, y) => y[1].max - x[1].max).slice(0, 15)
      .map(([k, v]) => `${k} ${f1(one(v))}/${f1(v.max)}`).join("  ");
    console.log(D(`    en ağırlar (ort/en kötü): ${top}`));
  }
}

// Build karşılaştırması: bilgi paneli açıkken kare ve arayüz süresi, parça ölçümleri.
const bids = Object.keys(builds).map(Number).filter(b => builds[b].info.frames || Object.keys(builds[b].parts).length)
  .sort((a, b) => a - b);
if (bids.length) {
  console.log("\n" + B("Build karşılaştırması (bilgi paneli açıkken)"));
  console.log(`  ${pad("build", 7)}${padl("kare", 8)}${padl("kare ms", 9)}${padl("arayüz ms", 11)}  parçalar (n · ort · en kötü ms)`);
  const f3 = v => Number(v).toFixed(3);
  for (const b of bids) {
    const g = builds[b];
    const n = g.info.frames;
    const parts = Object.entries(g.parts).sort((x, y) => y[1].sum - x[1].sum)
      .map(([k, v]) => `${k} ${v.n}·${f3(v.sum / v.n)}·${f3(v.max)}`).join("  ");
    const counts = Object.entries(g.counts).map(([k, v]) => `${k} ${v}`).join(" ");
    console.log(`  ${pad(b, 7)}${padl(n, 8)}${padl(n ? f1(g.info.ms / n) : "-", 9)}${padl(n ? (g.info.ui / n).toFixed(2) : "-", 11)}  ${parts}` +
      (counts ? D(`  [${counts}]`) : ""));
  }
  console.log(D("  arayüz ms: kare başına _refresh payı (tüm arayüz); parça: o yenilemenin kendisi. Az kareli satır gürültülüdür."));
}
