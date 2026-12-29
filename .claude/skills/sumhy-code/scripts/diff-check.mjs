#!/usr/bin/env node
// Soát phần thêm và sửa của Sumhy so với một commit gốc. Chỉ đọc, không gọi mạng.
//
//   node diff-check.mjs [--base <ref>] [--head <ref>] [--json]
//
//   --base  commit gốc để so (mặc định HEAD, tức là phần chưa commit)
//   --head  so tới commit này thay vì tệp đang có trên đĩa
//
// FAIL: phải sửa. REVIEW: đọc mã quanh dòng rồi kết luận.
// Thoát 0: không có FAIL. 1: có FAIL. 2: không chạy được.
import { execFileSync } from 'node:child_process';
import { readFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const LIB = 'core/src/lib.rs';
const ENGINE = 'core/src/engine.rs';
const SYNC = 'core/src/sync.rs';
const PHRASES = 'core/data/phrases.txt';
const SENTENCES = 'core/data/cau.txt';
const SHOTS = 'tools/shots.sh';
const SKILLS = '.claude/';
const BUILD_NUMBER = /CURRENT_PROJECT_VERSION: "(\d+)"/;

/** Tệp không được có trong repo. */
const BANNED_FILE = /(^|\/)(state(\.\w+)?\.json|state\.lock)$|\.(ipa|p12|p8|mobileprovision|cer|pem)$|(^|\/)\.env(\.|$)/;

const SECRETS = [
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, 'khóa riêng'],
  [/AIza[0-9A-Za-z_-]{35}/, 'khóa API Google'],
  [/gh[pousr]_[0-9A-Za-z]{36}|github_pat_\w{40}/, 'mã GitHub'],
  [/\bsk-[A-Za-z0-9_-]{24}/, 'khóa AI'],
];

/** Luật theo từng dòng thêm: mức, mã, tệp áp dụng, mẫu, lời báo. */
const LINE_RULES = [
  ['FAIL', 'DUONG-DAN', /./, /(^|[\s"'`(])[A-Z]:\\[\w.-]|\/Users\/(?!runner)\w+\//, 'đường dẫn trên máy cá nhân, repo này công khai'],
  ['FAIL', 'BO-KIEM', /\.rs$/, /#\[ignore/, 'bài kiểm bị tắt'],
  ['FAIL', 'KINH', /^(App|Shared|Widget)\/(?!Glass\.swift).*\.swift$/, /\.glassEffect\(/, 'dùng .glass() hoặc .pane() trong App/Glass.swift'],
  ['FAIL', 'NUOT-LOI', /\.swift$/, /catch\s*\{\s*\}/, 'catch rỗng'],
  ['REVIEW', 'EP-KIEU', /\.swift$/, /\btry!|\bas!/, 'app văng nếu sai, có chắc luôn đúng không?'],
  ['REVIEW', 'NHAT-KY', /\.swift$/, /\b(print|NSLog)\(/, 'nhật ký có lộ dữ liệu người dùng không? Có cần giữ không?'],
  ['REVIEW', 'MAU', /^(App|Shared|Widget)\/(?!.*Theme\.swift).*\.swift$/, /Color\(hex:/, 'màu cố định, đã đúng ở cả nền sáng và tối chưa? Nên đặt trong Theme.swift'],
  ['REVIEW', 'LUU-KHOA', /\.swift$/, /(UserDefaults|defaults\.set).*(api_?key|token|password|secret)/i, 'khóa và mã đăng nhập phải nằm trong Keychain'],
];

function parseArgs(argv) {
  const opt = { base: 'HEAD', head: null, json: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--json') opt.json = true;
    else if ((a === '--base' || a === '--head') && argv[i + 1]) opt[a.slice(2)] = argv[++i];
    else throw new Error(`tham số không hiểu: ${a}`);
  }
  return opt;
}

const git = (cwd, ...args) =>
  execFileSync('git', ['-c', 'core.quotepath=false', ...args], { cwd, encoding: 'utf8', maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'pipe'] });

/** Phần thay đổi, đã tách theo tệp. */
function readChange({ base, head }) {
  const root = git('.', 'rev-parse', '--show-toplevel').trim();
  const commit = (ref) => git(root, 'rev-parse', '--verify', `${ref}^{commit}`).trim();
  const tip = head && commit(head);
  // So với chỗ rẽ nhánh, để phần người khác vừa đẩy lên không bị tính là mình xóa.
  const from = git(root, 'merge-base', commit(base), tip ?? 'HEAD').trim();
  const range = tip ? [from, tip] : [from];
  const names = git(root, 'diff', '--no-renames', '--name-status', ...range).split('\n').filter(Boolean).map((l) => l.split('\t'));
  const loose = tip ? [] : git(root, 'ls-files', '--others', '--exclude-standard').split('\n').filter(Boolean);
  const before = (file) => { try { return git(root, 'show', `${from}:${file}`); } catch { return ''; } };
  const after = (file) => {
    if (!tip) return existsSync(join(root, file)) ? readFileSync(join(root, file), 'utf8') : '';
    try { return git(root, 'show', `${tip}:${file}`); } catch { return ''; }
  };
  const lines = parseLines(git(root, 'diff', '--no-renames', '--unified=0', ...range));
  for (const file of loose) {
    const text = after(file);
    if (!text.includes('\0')) lines.push(...text.split('\n').map((t, i) => ({ file, no: i + 1, text: t, added: true })));
  }
  return {
    added: [...names.filter(([s]) => s === 'A').map(([, f]) => f), ...loose],
    touched: new Set([...names.map(([, f]) => f), ...loose]),
    lines, before, after,
  };
}

function parseLines(diff) {
  const out = [];
  let file = '', oldFile = '', was = 0, now = 0, inHunk = false;
  for (const l of diff.split('\n')) {
    if (l.startsWith('diff --git ')) { inHunk = false; continue; }
    const hunk = /^@@ -(\d+)(?:,\d+)? \+(\d+)/.exec(l);
    if (hunk) { was = +hunk[1]; now = +hunk[2]; inHunk = true; continue; }
    if (!inHunk) {
      if (l.startsWith('--- ')) oldFile = l.replace(/^--- (a\/)?/, '').trimEnd();
      if (l.startsWith('+++ ')) file = l === '+++ /dev/null' ? oldFile : l.replace(/^\+\+\+ (b\/)?/, '').trimEnd();
      continue;
    }
    if (l.startsWith('+')) out.push({ file, no: now++, text: l.slice(1), added: true });
    if (l.startsWith('-')) out.push({ file, no: was++, text: l.slice(1), added: false });
  }
  return out;
}

/** Tên các lệnh trong hai `match` của `run()`, kèm số dòng. */
function ops(source) {
  const lines = source.split('\n');
  const start = lines.findIndex((l) => /match str_of\("op"\)/.test(l));
  if (start < 0) return null;
  const length = lines.slice(start).findIndex((l) => l === '}');
  const found = [];
  let depth = null;
  lines.slice(start + 1, start + length).forEach((l, i) => {
    // Chỉ nhận nhánh ở đúng độ thụt của match ngoài (8) và match trong (16).
    const arm = /^( {8}| {16})((?:"\w+"(?: \| )?)+)(?: if .*)? =>/.exec(l);
    if (/^ {12}match other \{/.test(l)) depth = 16;
    if (!arm || (arm[1].length === 16 && depth !== 16)) return;
    for (const [, name] of arm[2].matchAll(/"(\w+)"/g)) found.push({ name, no: start + i + 2 });
  });
  return found;
}

const isTest = (source, no) => {
  const at = source.split('\n').findIndex((l) => l.startsWith('#[cfg(test)]'));
  return at >= 0 && no > at;
};

const count = (text, pattern) => (text.match(pattern) ?? []).length;

function checkFiles(change, add) {
  for (const file of change.added) {
    if (BANNED_FILE.test(file)) add('FAIL', 'TEP-CAM', file, 0, 'tệp này không được vào repo');
  }
}

function checkLines(change, add) {
  for (const { file, no, text, added } of change.lines) {
    if (!added) continue;
    if (file !== 'App/GoogleService-Info.plist') {
      for (const [pattern, what] of SECRETS) if (pattern.test(text)) add('FAIL', 'KHOA', file, no, `có vẻ là ${what}`);
    }
    if (/^\s*(\/\/|#(?!\[))/.test(text) && !/[A-Z]:\\/.test(text)) continue;
    for (const [level, code, where, pattern, note] of LINE_RULES) {
      if (file.startsWith(SKILLS) && code !== 'DUONG-DAN') continue;
      if (where.test(file) && pattern.test(text)) add(level, code, file, no, note);
    }
  }
}

function checkCore(change, add) {
  const { touched, before, after, lines } = change;
  if (touched.has(LIB)) {
    const list = ops(after(LIB));
    if (!list?.length) add('REVIEW', 'LENH', LIB, 0, 'không đọc được danh sách lệnh, hãy tự tìm tên trùng');
    const seen = new Map();
    for (const { name, no } of list ?? []) {
      if (seen.has(name)) add('FAIL', 'TRUNG-LENH', LIB, no, `lệnh "${name}" đã có ở dòng ${seen.get(name)}, một trong hai không bao giờ chạy`);
      else seen.set(name, no);
    }
    const old = new Set((ops(before(LIB)) ?? []).map((o) => o.name));
    const tests = after(LIB).split('#[cfg(test)]')[1] ?? '';
    for (const { name, no } of list ?? []) {
      if (!old.has(name) && !tests.includes(`"${name}"`)) add('REVIEW', 'THIEU-KIEM', LIB, no, `lệnh mới "${name}" chưa thấy bài kiểm trong lib.rs`);
    }
  }
  for (const file of [...touched].filter((f) => /^core\/src\/.*\.rs$/.test(f))) {
    const [was, now] = [before(file), after(file)].map((t) => count(t, /#\[test\]/g));
    if (now < was) add('FAIL', 'MAT-KIEM', file, 0, `số bài kiểm giảm từ ${was} xuống ${now}`);
    const source = after(file);
    for (const l of lines) {
      if (l.file === file && l.added && /\.unwrap\(\)/.test(l.text) && !isTest(source, l.no)) add('REVIEW', 'UNWRAP', file, l.no, 'dữ liệu này có thể thiếu hoặc hỏng không?');
    }
  }
  const state = (text) => /pub struct State \{([\s\S]*?)\n\}/.exec(text)?.[1].replace(/\s*\/\/\/.*/g, '');
  if (touched.has(ENGINE) && state(before(ENGINE)) !== state(after(ENGINE))) {
    const synced = touched.has(SYNC) ? '' : ' sync.rs chưa đổi.';
    add('REVIEW', 'TRANG-THAI', ENGINE, 0, `State đã đổi.${synced} Đi hết danh sách "Thêm một trường vào State"`);
  }
  const schema = (text, pattern) => pattern.exec(text)?.[1];
  const [rust, swift] = [schema(after(SYNC), /SCHEMA: \w+ = (\d+)/), schema(after('App/Firebase.swift'), /schema = (\d+)/)];
  if (rust && swift && rust !== swift) add('FAIL', 'SCHEMA', SYNC, 0, `lõi dùng ${rust}, App/Firebase.swift dùng ${swift}`);
  const exported = [...after(LIB).matchAll(/extern "C" fn (\w+)/g)].map((m) => m[1]);
  for (const fn of touched.has(LIB) ? exported : []) {
    if (!after('Shared/Bridge.h').includes(`${fn}(`)) add('FAIL', 'CAU-NOI', LIB, 0, `${fn} chưa khai báo trong Shared/Bridge.h`);
  }
}

function checkContent(change, add) {
  const { touched, before, after } = change;
  const rows = (text) => new Map(text.split(/\r?\n/).filter((l) => l && !l.startsWith('#')).map((l) => [l.split('|')[0], l.split('|')]));
  if (touched.has(PHRASES)) {
    const now = rows(after(PHRASES));
    for (const [id, row] of rows(before(PHRASES))) {
      if (!now.has(id)) add('FAIL', 'MAT-MA', PHRASES, 0, `mã ${id} biến mất, tiến độ của người học gắn với mã này`);
      else if (now.get(id)[4] !== row[4]) add('REVIEW', 'DOI-CUM', PHRASES, 0, `mã ${id} đổi từ "${row[4]}" sang "${now.get(id)[4]}", có còn là cùng một cụm không?`);
    }
  }
  // Phiên âm chỉ phụ thuộc cụm và câu, nên sửa nghĩa thì không cần sinh lại.
  const english = (text, ...columns) => [...rows(text).values()].map((r) => columns.map((c) => r[c]).join('|')).join('\n');
  const moved = (file, ...columns) => touched.has(file) && english(before(file), ...columns) !== english(after(file), ...columns);
  if (moved(PHRASES, 0, 4) && !touched.has('core/data/ipa.txt')) add('FAIL', 'PHIEN-AM', PHRASES, 0, 'chưa sinh lại core/data/ipa.txt');
  if ((moved(PHRASES, 0, 7) || moved(SENTENCES, 0, 1)) && !touched.has('core/data/ipa_cau.txt')) {
    add('FAIL', 'PHIEN-AM', touched.has(SENTENCES) ? SENTENCES : PHRASES, 0, 'chưa sinh lại core/data/ipa_cau.txt');
  }
}

/** Trường bắt buộc mới của Card và Entry làm khung đang chạy từ bản cũ giải mã hỏng. */
function checkCards(change, add) {
  const file = 'Shared/Core.swift';
  if (!change.touched.has(file)) return;
  const required = (text, type) => {
    const body = new RegExp(`struct ${type}\\b[^{]*\\{([\\s\\S]*?)\\n\\}`).exec(text)?.[1] ?? '';
    return body.split('\n').flatMap((l) => {
      const m = /^ {4}(?:let|var) ([\w, ]+): ([^={]+)$/.exec(l.trimEnd());
      return m && !m[2].trim().endsWith('?') ? m[1].split(', ') : [];
    });
  };
  for (const type of ['Card', 'Entry']) {
    const old = new Set(required(change.before(file), type));
    if (!old.size) continue;
    for (const name of required(change.after(file), type).filter((n) => !old.has(n))) {
      add('FAIL', 'TRUONG-MOI', file, 0, `${type}.${name} phải là Optional, vì khung đang chạy từ bản cũ chưa có`);
    }
  }
}

function checkApp(change, add) {
  const { touched, added, before, after } = change;
  const screens = added.filter((f) => /^App\/\w+View\.swift$/.test(f));
  if (screens.length && !touched.has(SHOTS)) add('REVIEW', 'THIEU-ANH', screens[0], 0, 'màn mới nhưng tools/shots.sh chưa đổi');
  for (const file of [...touched].filter((f) => /^App\/.*\.swift$/.test(f))) {
    const [was, now] = [before(file), after(file)];
    const room = (t) => count(t, /ScrollView/g) - count(t, /\.shadowRoom\(/g);
    if (/\.glass\(/.test(now) && room(now) > room(was)) add('REVIEW', 'BONG', file, 0, 'ScrollView mới chưa có .shadowRoom(), bóng kính có bị cắt không?');
  }
  const code = [...touched].some((f) => /^(App|Shared|Widget|core\/(src|data))\//.test(f));
  const number = (text) => Number(BUILD_NUMBER.exec(text)?.[1] ?? 0);
  if (code && number(after('project.yml')) <= number(before('project.yml'))) {
    add('REVIEW', 'SO-BAN', 'project.yml', 0, 'chưa tăng CURRENT_PROJECT_VERSION, cần tăng nếu bản này giao cho người dùng');
  }
}

function main() {
  const opt = parseArgs(process.argv.slice(2));
  const change = readChange(opt);
  const found = [];
  const add = (level, code, file, no, note) => found.push({ level, code, file, line: no, note });
  for (const check of [checkFiles, checkLines, checkCore, checkContent, checkCards, checkApp]) check(change, add);
  found.sort((a, b) => a.level.localeCompare(b.level) || a.file.localeCompare(b.file) || a.line - b.line);
  const fails = found.filter((f) => f.level === 'FAIL').length;
  if (opt.json) console.log(JSON.stringify(found, null, 2));
  else {
    for (const f of found) console.log(`${f.level.padEnd(6)} ${f.code.padEnd(11)} ${f.file}${f.line ? `:${f.line}` : ''}  ${f.note}`);
    console.log(`${change.touched.size} tệp thay đổi, ${fails} FAIL, ${found.length - fails} REVIEW`);
  }
  return fails ? 1 : 0;
}

try {
  process.exitCode = main();
} catch (e) {
  console.error(`diff-check không chạy được: ${e.stderr?.trim() || e.message}`);
  process.exitCode = 2;
}
