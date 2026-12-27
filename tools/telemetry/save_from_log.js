// Telemetri günlüğündeki oyun kaydı kopyalarını çıkarır ("ev":"save" satırları).
//
//   node tools/telemetry/save_from_log.js <günlük.jsonl> [çıkış klasörü]
//
// Çıkan .json, oyunun kayıt biçimidir (SaveGame.capture): tools/replay_save.gd
// ile yavaşlık bilgisayarda birebir koşturulur.
const fs = require("fs"), path = require("path"), zlib = require("zlib");
const [log, out = path.dirname(process.argv[2] || ".")] = process.argv.slice(2);
if (!log) { console.error("kullanım: node save_from_log.js <günlük.jsonl> [klasör]"); process.exit(1); }
let n = 0;
for (const line of fs.readFileSync(log, "utf8").split("\n")) {
  if (!line.includes('"ev":"save"')) continue;
  let e; try { e = JSON.parse(line); } catch { continue; }
  if (!e.gz) { console.log(`t=${e.t}: atlanmış (${e.skipped} bayt)`); continue; }
  const file = path.join(out, `${path.basename(log, ".jsonl")}-kayit${n++}.json`);
  fs.writeFileSync(file, zlib.gunzipSync(Buffer.from(e.gz, "base64")));
  console.log(`t=${e.t} → ${file}`);
}
if (!n) console.log("bu günlükte oyun kaydı yok");
