// Kiểm bộ cụm từ và sinh IPA giọng Mỹ từ CMU Pronouncing Dictionary.
//   node tools/content.mjs check          kiểm trường, độ dài, trùng lặp
//   node tools/content.mjs ipa <out.txt>  sinh IPA của cụm (cần gói cmu-pronouncing-dictionary)
//   node tools/content.mjs cau <out.txt>  sinh IPA của câu ví dụ, mỗi chữ trong câu một mục, để chấm phát âm cả câu
//   node tools/content.mjs noi            kiểm mọi chữ trong bài luyện nói đều có trong từ điển phát âm
import { readFileSync, writeFileSync } from 'node:fs';

const rows = readFileSync(new URL('../core/data/phrases.txt', import.meta.url), 'utf8')
  .split(/\r?\n/)
  .filter((l) => l && !l.startsWith('#'))
  .map((l) => l.split('|'));

/** Câu ví dụ thứ hai trở đi: "mã|câu|dịch". */
const more = readFileSync(new URL('../core/data/cau.txt', import.meta.url), 'utf8')
  .split(/\r?\n/)
  .filter(Boolean)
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
    if (vi.length > 25) bad(`nghĩa dài ${vi.length}`);
    if (en.length > 55) bad(`định nghĩa dài ${en.length}`);
    if (ex.length > 95) bad(`ví dụ dài ${ex.length}`);
    if (meanings.has(vi)) bad(`trùng nghĩa với ${meanings.get(vi)}`);
    meanings.set(vi, id);
    counts[topic] = (counts[topic] ?? 0) + 1;
  }
  const first = new Map(rows.map((r) => [r[0], r[7]]));
  const seen = new Set();
  for (const r of more) {
    if (r.length !== 3 || !first.has(r[0])) problems.push(`cau.txt: dòng sai ${r.join('|')}`);
    else if (r[1].length > 95) problems.push(`${r[0]}: ví dụ thêm dài ${r[1].length}`);
    if (seen.has(r[1]) || first.get(r[0]) === r[1]) problems.push(`${r[0]}: lặp câu ví dụ`);
    seen.add(r[1]);
  }
  console.log(rows.length, 'cụm,', more.length, 'câu thêm', counts);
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
  'z060:elaborate': 'ɪˈlæbəˌreɪt', 'z017:coordinate': 'koʊˈɔrdəˌneɪt',
  'v28:lead': 'lid', 'v62:use': 'juz', 'g04:use': 'juz', 'p09:read': 'rid', 'b05:close': 'kloʊz',
  'v07:impact': 'ˈɪmpækt', 'v62:transport': 'ˈtrænspɔrt', 'g04:inside': 'ˈɪnsaɪd',
  'i046:advocate': 'ˈædvəˌkeɪt', 'i107:implement': 'ˈɪmpləˌmɛnt', 'i110:increase': 'ˈɪnˌkris', 'i126:address': 'əˈdrɛs',
  't051:resume': 'ˈrɛzəˌmeɪ', 't099:conduct': 'kənˈdʌkt', 'h161:insult': 'ˈɪnˌsʌlt', 'h172:read': 'rid',
  'c30:live': 'lɪv', 'w42:use': 'jus', 'y11:project': 'prəˈdʒɛkt', 'n21:update': 'ˈʌpˌdeɪt', 'w15:update': 'ˈʌpˌdeɪt',
  'j005:resume': 'ˈrɛzəˌmeɪ', 'j022:year-end': 'ˌjɪrˈɛnd', 'j027:survey': 'ˈsɝˌveɪ', 'j029:lead': 'lid', 'j070:conduct': 'kənˈdʌkt', 'j070:survey': 'ˈsɝˌveɪ',
  'j115:permit': 'ˈpɝˌmɪt',
};
const FIXED = {
  ai: 'ˌeɪˈaɪ', sandcastle: 'ˈsændˌkæsəl', summative: 'ˈsʌmətɪv', biomarker: 'ˈbaɪoʊˌmɑrkɚ', comorbidity: 'ˌkoʊmɔrˈbɪdəti',
  contraindication: 'ˌkɑntrəˌɪndɪˈkeɪʃən', chatbot: 'ˈtʃætˌbɑt', chatbots: 'ˈtʃætˌbɑts', individuation: 'ˌɪndəˌvɪdʒuˈeɪʃən',
  overthink: 'ˌoʊvɚˈθɪŋk', conscientiousness: 'ˌkɑnʃiˈɛnʃəsnəs', agreeableness: 'əˈɡriəbəlnəs', neuroticism: 'nʊˈrɑtəˌsɪzəm',
  "clown's": 'klaʊnz',
  tv: 'ˌtiˈvi', advantage: 'ədˈvæntɪdʒ', advice: 'ədˈvaɪs', outside: 'ˌaʊtˈsaɪd', bathroom: 'ˈbæθrum',
  reduce: 'rɪˈdus', progress: 'ˈprɑɡrɛs', access: 'ˈæksɛs', deadline: 'ˈdɛdlaɪn', okay: 'oʊˈkeɪ',
  verbose: 'vɚˈboʊs', outweigh: 'ˌaʊtˈweɪ', inventory: 'ˈɪnvənˌtɔri', audacity: 'ɔˈdæsəti', laconic: 'ləˈkɑnɪk', advertisement: 'ˌædvɚˈtaɪzmənt',
  'work-life': 'ˈwɝkˌlaɪf', 'round-trip': 'ˈraʊndˌtrɪp', 'on-the-job': 'ˌɑnðəˈdʒɑb', 'carry-on': 'ˈkæriˌɑn', 'double-edged': 'ˌdʌbəlˈɛdʒd',
  epistrophe: 'ɪˈpɪstrəfi', "pinocchio's": 'pɪˈnoʊkioʊz', hai: 'haɪ', fastens: 'ˈfæsənz', "ex's": 'ˈɛksɪz', gaslighted: 'ˈɡæsˌlaɪtɪd',
  // CMU chỉ có cách đọc của danh từ hoặc tính từ, trong kho là động từ.
  combine: 'kəmˈbaɪn', recall: 'rɪˈkɔl', overlap: 'ˌoʊvɚˈlæp', overlaps: 'ˌoʊvɚˈlæps', exploit: 'ɪkˈsplɔɪt', duration: 'dʊˈreɪʃən', refund: 'ˈriˌfʌnd',
  attribute: 'əˈtrɪbjut', attributes: 'əˈtrɪbjuts',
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

// Từ có hai cách đọc, chọn theo nghĩa trong câu ví dụ. Mã đứng trước dấu hai chấm chỉ áp dụng cho câu đó.
const IN_SENTENCE = {
  'z060:elaborate': 'ɪˈlæbəˌreɪt', 'z060#1:elaborate': 'ɪˈlæbəˌreɪt', 'o039:read': 'rɛd', 'o135#1:use': 'jus', 'o135:use': 'jus', wound: 'wund',
  'z017:coordinate': 'koʊˈɔrdəˌneɪt', 'z017#1:coordinate': 'koʊˈɔrdəˌneɪt',
  update: 'ˈʌpˌdeɪt', 'w42:use': 'jus', 'y11:project': 'prəˈdʒɛkt', 'e30:read': 'rɛd', 'y18:read': 'rɛd', 'w38:estimate': 'ˈɛstəˌmeɪt',
  survey: 'ˈsɝˌveɪ', use: 'juz', live: 'lɪv', subject: 'ˈsʌbdʒɪkt', read: 'rid', close: 'kloʊz', graduates: 'ˈɡrædʒəwəts',
  wind: 'wɪnd', lead: 'lid', discount: 'ˈdɪskaʊnt', resume: 'ˈrɛzəˌmeɪ', tears: 'tɪrz', record: 'ˈrɛkɚd', insult: 'ˈɪnˌsʌlt',
  impact: 'ˈɪmpækt', transport: 'ˈtrænspɔrt', rehabilitates: 'ˌrihəˈbɪləˌteɪts', "an's": 'ænz', 'p.m': 'ˌpiˈɛm', placated: 'ˈpleɪˌkeɪtɪd',
  un: 'ˌjuˈɛn', 'x-rays': 'ˈɛksˌreɪz',
  'h033:read': 'rɛd', 'h058:read': 'rɛd', 'g13:close': 'kloʊs', 'x071:lives': 'lɪvz', 'i084:lives': 'laɪvz',
  'i126:address': 'əˈdrɛs', 'i046:advocate': 'ˈædvəˌkeɪt', 'i110:increase': 'ˈɪnˌkris',
  'g13#1:close': 'kloʊs', 'i115#1:close': 'kloʊs', 'h129#1:close': 'kloʊs', 'h157#1:close': 'kloʊs', 'q11#1:close': 'kloʊs', 't082#1:read': 'rɛd', 'h127#1:read': 'rɛd', 'm21#1:read': 'rɛd', 'w42#1:use': 'jus', 't041#1:live': 'laɪv', 'h040#1:live': 'laɪv', 'y11#1:projects': 'prəˈdʒɛkts', 'n04#1:record': 'rəˈkɔrd', 'i126#1:address': 'əˈdrɛs', 'i107#1:implement': 'ˈɪmpləˌmɛnt', 'i110#1:increase': 'ˈɪnˌkris',
  'j022:year-end': 'ˌjɪrˈɛnd', 'j022#1:year-end': 'ˌjɪrˈɛnd', 'j029:dr': 'ˈdɑktɚ', 'a037:dr': 'ˈdɑktɚ', 'j070:conduct': 'kənˈdʌkt',
  'j115:permit': 'ˈpɝˌmɪt', 'j115#1:permit': 'ˈpɝˌmɪt', 'j132#1:close': 'kloʊs', 'j138:live': 'laɪv', 'j138#1:live': 'laɪv',
  'j215:use': 'jus', 'j215#1:use': 'jus', 'a011:uses': 'ˈjuzəz', 'a020:uses': 'ˈjuzəz', 'a019#1:houses': 'ˈhaʊzəz', 'a054:lives': 'laɪvz',
};
const ONES = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ');
const TENS = '- - twenty thirty forty fifty sixty seventy eighty ninety'.split(' ');
const DAYS = { 1: 'first', 10: 'tenth', 31: 'thirty first' };

function numberWords(n) {
  if (n < 20) return [ONES[n]];
  if (n < 100) return [TENS[Math.floor(n / 10)], ...(n % 10 ? [ONES[n % 10]] : [])];
  const [unit, name] = n < 1000 ? [100, 'hundred'] : [1000, 'thousand'];
  return [...numberWords(Math.floor(n / unit)), name, ...(n % unit ? numberWords(n % unit) : [])];
}

/** Cách đọc một chữ có số. `before` là chữ đứng trước, để đọc ngày thành số thứ tự. */
function readNumber(w, before) {
  if (w === '50th') return ['fiftieth'];
  if (w === '1990s') return ['nineteen', 'nineties'];
  if (w === '2020') return ['twenty', 'twenty'];
  if (/^(may|june|december)$/i.test(before)) return DAYS[w].split(' ');
  if (!/^[\d,]+$/.test(w)) throw new Error(`chưa biết đọc ${w}`);
  return numberWords(+w.replaceAll(',', ''));
}

async function sentences(out) {
  const { dictionary } = await import('cmu-pronouncing-dictionary');
  const missing = [];
  // Câu thêm có mã kèm số thứ tự: "v01#1".
  const order = {};
  const all = [
    ...rows.map((r) => [r[0], r[7]]),
    ...more.map(([id, en]) => [`${id}#${(order[id] = (order[id] ?? 0) + 1)}`, en]),
  ];
  const lines = all.map(([id, example]) => {
    const words = example.split(' ').map((w) => w.replace(/[’‘]/g, "'").replace(/^[^\w]+|[^\w]+$/g, '').toLowerCase());
    const parts = words.map((w, i) => {
      const known = IN_SENTENCE[`${id}:${w}`] ?? IN_SENTENCE[w] ?? FIXED[w];
      if (known) return known;
      if (WEAK[w] && i < words.length - 1) return WEAK[w];
      const pieces = /\d/.test(w) ? readNumber(w, words[i - 1] ?? '') : dictionary[w] ? [w] : w.split('-');
      return pieces
        .map((x) => {
          const said = IN_SENTENCE[x] ?? FIXED[x] ?? (pieces.length > 1 ? WEAK[x] : undefined);
          if (said) return said;
          if (dictionary[x]) return wordIpa(dictionary[x].split(' '));
          missing.push(`${id}:${x}`);
          return '?';
        })
        .join('');
    });
    return `${id}|${parts.join(' ')}`;
  });
  writeFileSync(out, lines.join('\n') + '\n');
  if (missing.length) {
    console.error('Không có trong từ điển:', missing.join(', '));
    process.exit(1);
  }
}

/** Thiếu một chữ thì app không chấm được cả câu đó. */
async function talks() {
  const { dictionary } = await import('cmu-pronouncing-dictionary');
  const all = JSON.parse(readFileSync(new URL('../core/data/talks.json', import.meta.url), 'utf8'));
  const words = all.flatMap((t) => t.lines.flatMap((l) => l.en.toLowerCase().split(' ').map((w) => w.replace(/^[^a-z]+|[^a-z]+$/g, ''))));
  const missing = [...new Set(words)].filter((w) => !dictionary[w] && !w.split('-').every((x) => dictionary[x]));
  if (missing.length) {
    console.error('Bài luyện nói có chữ ngoài từ điển:', missing.join(', '));
    process.exit(1);
  }
  console.log(`${all.length} bài luyện nói`);
}

if (process.argv[2] === 'noi') await talks();
else if (process.argv[2] === 'ipa') await ipa(process.argv[3]);
else if (process.argv[2] === 'cau') await sentences(process.argv[3]);
else if (process.argv[2] === 'dict') {
  // Từ điển phát âm cho từ người học tự thêm. Mỗi dòng: "hello HH AH0 L OW1".
  const { dictionary } = await import('cmu-pronouncing-dictionary');
  writeFileSync(process.argv[3], Object.entries(dictionary).filter(([w]) => !w.includes('(')).map(([w, p]) => `${w} ${p}`).join('\n') + '\n');
}
else check();
