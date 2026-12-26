// Kiểm bộ cụm từ và sinh IPA giọng Mỹ từ CMU Pronouncing Dictionary.
//   node tools/content.mjs check          kiểm trường, độ dài, trùng lặp
//   node tools/content.mjs ipa <out.txt>  sinh IPA (cần gói cmu-pronouncing-dictionary)
import { readFileSync, writeFileSync } from 'node:fs';

const rows = readFileSync(new URL('../core/data/phrases.txt', import.meta.url), 'utf8')
  .split(/\r?\n/)
  .filter((l) => l && !l.startsWith('#'))
  .map((l) => l.split('|'));

function check() {
  const ids = new Set();
  const meanings = new Map();
  const counts = {};
  const problems = [];
  for (const r of rows) {
    const [id, topic, , , , vi, en, ex] = r;
    const bad = (m) => problems.push(`${id}: ${m}`);
    if (r.length !== 9 || r.some((x) => !x.trim())) bad(`có ${r.length} trường, cần 9`);
    if (ids.has(id)) bad('trùng mã');
    ids.add(id);
    // Giới hạn chữ của widget Màn hình khóa.
    if (vi.length > 20) bad(`nghĩa dài ${vi.length}`);
    if (en.length > 45) bad(`định nghĩa dài ${en.length}`);
    if (ex.length > 50) bad(`ví dụ dài ${ex.length}`);
    if (meanings.has(vi)) bad(`trùng nghĩa với ${meanings.get(vi)}`);
    meanings.set(vi, id);
    counts[topic] = (counts[topic] ?? 0) + 1;
  }
  console.log(rows.length, counts);
  if (problems.length) {
    console.error(problems.join('\n'));
    process.exit(1);
  }
}

const VOWELS = {
  AA: 'ɑ', AE: 'æ', AH: 'ʌ', AO: 'ɔ', AW: 'aʊ', AY: 'aɪ', EH: 'ɛ', ER: 'ɝ', EY: 'eɪ',
  IH: 'ɪ', IY: 'i', OW: 'oʊ', OY: 'ɔɪ', UH: 'ʊ', UW: 'u',
};
const CONS = {
  B: 'b', CH: 'tʃ', D: 'd', DH: 'ð', F: 'f', G: 'ɡ', HH: 'h', JH: 'dʒ', K: 'k', L: 'l', M: 'm', N: 'n',
  NG: 'ŋ', P: 'p', R: 'r', S: 's', SH: 'ʃ', T: 't', TH: 'θ', V: 'v', W: 'w', Y: 'j', Z: 'z', ZH: 'ʒ',
};
// Từ chức năng đọc nhẹ trong cụm.
const WEAK = { a: 'ə', an: 'ən', the: 'ðə', of: 'əv', to: 'tə', and: 'ənd', for: 'fɚ', your: 'jɚ', from: 'frəm' };
// Từ điển lấy cách đọc đầu tiên, không biết từ loại. Các từ dưới đây phải đọc theo nghĩa trong cụm.
const BY_PHRASE = {
  'v28:lead': 'lid', 'v62:use': 'juz', 'g04:use': 'juz', 'p09:read': 'rid', 'b05:close': 'kloʊz',
  'v07:impact': 'ˈɪmpækt', 'v62:transport': 'ˈtrænspɔrt', 'g04:inside': 'ˈɪnsaɪd',
  'i046:advocate': 'ˈædvəˌkeɪt', 'i107:implement': 'ˈɪmpləˌmɛnt', 'i110:increase': 'ˈɪnˌkris', 'i126:address': 'əˈdrɛs',
  't051:resume': 'ˈrɛzəˌmeɪ', 't099:conduct': 'kənˈdʌkt', 'h161:insult': 'ˈɪnˌsʌlt', 'h172:read': 'rid',
};
const FIXED = {
  tv: 'ˌtiˈvi', advantage: 'ədˈvæntɪdʒ', advice: 'ədˈvaɪs', outside: 'ˌaʊtˈsaɪd', bathroom: 'ˈbæθrum',
  reduce: 'rɪˈdus', progress: 'ˈprɑɡrɛs', access: 'ˈæksɛs', deadline: 'ˈdɛdlaɪn', okay: 'oʊˈkeɪ',
  verbose: 'vɚˈboʊs', outweigh: 'ˌaʊtˈweɪ', inventory: 'ˈɪnvənˌtɔri', audacity: 'ɔˈdæsəti', laconic: 'ləˈkɑnɪk', advertisement: 'ˌædvɚˈtaɪzmənt',
  'work-life': 'ˈwɝkˌlaɪf', 'round-trip': 'ˈraʊndˌtrɪp', 'on-the-job': 'ˌɑnðəˈdʒɑb', 'carry-on': 'ˈkæriˌɑn', 'double-edged': 'ˌdʌbəlˈɛdʒd',
  epistrophe: 'ɪˈpɪstrəfi',
};
const ONSETS = new Set(
  ('P R|P L|B R|B L|T R|D R|K R|K L|K W|G R|G L|F R|F L|TH R|SH R|S P|S T|S K|S M|S N|S W|S L|T W|S P R|S T R|S K R|S P L|S K W|P Y|B Y|K Y|M Y|F Y|HH Y|V Y')
    .split('|'),
);

function wordIpa(phones) {
  const syl = [];
  let cons = [];
  for (const p of phones) {
    if (/\d$/.test(p)) {
      let onset = [];
      while (cons.length) {
        const next = [cons.at(-1), ...onset];
        const ok = next.length === 1 ? next[0] !== 'NG' : ONSETS.has(next.join(' '));
        if (!ok) break;
        onset = next;
        cons.pop();
      }
      if (syl.length) syl.at(-1).coda.push(...cons);
      else onset = [...cons, ...onset];
      cons = [];
      syl.push({ onset, v: p.slice(0, -1), s: p.at(-1), coda: [] });
    } else cons.push(p);
  }
  if (syl.length) syl.at(-1).coda.push(...cons);
  return syl
    .map(({ onset, v, s, coda }) => {
      let vowel = VOWELS[v];
      if (s === '0' && v === 'AH') vowel = 'ə';
      if (s === '0' && v === 'ER') vowel = 'ɚ';
      const mark = syl.length === 1 || s === '0' ? '' : s === '1' ? 'ˈ' : 'ˌ';
      return mark + onset.map((c) => CONS[c]).join('') + vowel + coda.map((c) => CONS[c]).join('');
    })
    .join('');
}

async function ipa(out) {
  const { dictionary } = await import('cmu-pronouncing-dictionary');
  const missing = [];
  const lines = rows.map(([id, , , , phrase]) => {
    const words = phrase.toLowerCase().split(/\s+/);
    const parts = words.map((w, i) => {
      const known = BY_PHRASE[`${id}:${w}`] ?? FIXED[w];
      if (known) return known;
      if (WEAK[w] && words.length > 1 && !(i === words.length - 1 && w !== 'the')) return WEAK[w];
      // Từ ghép có gạch nối thì đọc liền từng phần.
      const pieces = dictionary[w] ? [w] : w.split('-');
      return pieces
        .map((x) => {
          const said = BY_PHRASE[`${id}:${x}`] ?? FIXED[x] ?? (pieces.length > 1 ? WEAK[x] : undefined);
          if (said) return said;
          if (dictionary[x]) return wordIpa(dictionary[x].split(' '));
          missing.push(`${id}:${x}`);
          return '?';
        })
        .join('');
    });
    return `${id}|/${parts.join(' ')}/`;
  });
  writeFileSync(out, lines.join('\n') + '\n');
  if (missing.length) console.error('Không có trong từ điển:', missing.join(', '));
}

if (process.argv[2] === 'ipa') await ipa(process.argv[3]);
else check();
