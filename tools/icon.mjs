// Vẽ biểu tượng app: ngọn đèn sáng trên nền trời đêm. Chạy: node tools/icon.mjs <out.png>
import { deflateSync, crc32 } from 'node:zlib';
import { writeFileSync } from 'node:fs';

const N = 1024;
const mix = (a, b, t) => a.map((x, i) => x + (b[i] - x) * Math.min(1, Math.max(0, t)));
const hill = (x, base, amp, shift) => base - amp * Math.sin(shift + x * 5) - (amp / 2) * Math.sin(shift * 2 + x * 11);

const raw = Buffer.alloc(N * (N * 3 + 1));
for (let y = 0; y < N; y++) {
  for (let x = 0; x < N; x++) {
    const u = x / N, v = y / N;
    let c = mix([6, 16, 28], [22, 58, 106], v);
    for (const [sx, sy] of [[0.16, 0.18], [0.3, 0.09], [0.82, 0.16], [0.9, 0.36], [0.1, 0.42], [0.7, 0.07]]) {
      const d = Math.hypot(u - sx, v - sy);
      c = mix(c, [255, 255, 255], (0.008 - d) * 300);
    }
    const d = Math.hypot(u - 0.5, v - 0.45);
    c = mix(c, [249, 203, 109], Math.max(0, 0.6 - d * 1.35) ** 1.6);
    if (v > hill(u, 0.8, 0.035, 0.6)) c = mix(c, [23, 55, 95], 0.85);
    if (v > hill(u, 0.88, 0.03, 2.4)) c = [14, 39, 71];
    c = mix(c, [255, 227, 163], (0.205 - d) * N * 0.5);
    c = mix(c, [245, 186, 110], (0.185 - d) * N * 0.5);
    const o = y * (N * 3 + 1) + 1 + x * 3;
    for (let i = 0; i < 3; i++) raw[o + i] = Math.round(c[i]);
  }
}

const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type), data]);
  const out = Buffer.alloc(body.length + 8);
  out.writeUInt32BE(data.length, 0);
  body.copy(out, 4);
  out.writeUInt32BE(crc32(body), body.length + 4);
  return out;
};
const head = Buffer.alloc(13);
head.writeUInt32BE(N, 0);
head.writeUInt32BE(N, 4);
head.set([8, 2, 0, 0, 0], 8);
writeFileSync(
  process.argv[2],
  Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', head),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]),
);
