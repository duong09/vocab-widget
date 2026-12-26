// Ghép kết quả của eval/fit.py với bảng âm và các mốc đổi sang thang 100.
//   node tools/scale.mjs <mang-16-0.json> <classes.json>
import { readFileSync, writeFileSync } from 'node:fs';
const read = (f) => JSON.parse(readFileSync(f, 'utf8'));
const short = (x) =>
  Array.isArray(x) ? x.map(short) : typeof x === 'number' ? +x.toPrecision(5) : Object.fromEntries(Object.entries(x).map(([k, v]) => [k, short(v)]));
const out = {
  classes: read(process.argv[3]),
  ...short(read(process.argv[2])),
  // Âm dưới 60 (đỏ): khoảng 8 trên 10 lần chuyên gia cũng trừ điểm.
  phone_points: [[0, 5], [1, 60], [1.6, 80], [1.9, 95], [2, 100]],
  // Cụm 80 điểm: trên phần học, 90% lượt mà mọi từ được chuyên gia cho từ 8/10 sẽ qua.
  phrase_points: [[3, 5], [5.1, 30], [7.4, 60], [8.94, 80], [9.6, 90], [10.1, 100]],
};
writeFileSync(new URL('../core/data/scale.json', import.meta.url), JSON.stringify(out));
