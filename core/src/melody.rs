//! Đo cách nhấn nhá của một câu: mỗi âm tiết cao, to và dài bao nhiêu, nghỉ ở đâu, cuối câu lên hay xuống.

use crate::gop::PHONES;
use crate::pitch::{self, Frame};
use crate::speech;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

/// Model âm trả một hàng cho mỗi 20 ms.
const ROW: f32 = 0.02;
const TICK: f32 = pitch::HOP as f32 / pitch::RATE as f32;
const VOWELS: [&str; 15] = ["AA", "AE", "AH", "AO", "AW", "AY", "EH", "ER", "EY", "IH", "IY", "OW", "OY", "UH", "UW"];

/// Một âm tiết trong bản ghi.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Beat {
    /// Thứ tự của từ trong câu.
    pub word: usize,
    /// 1 là trọng âm chính, 2 là trọng âm phụ, 0 là âm nhẹ hoặc từ một âm tiết.
    pub stress: u8,
    pub start: f32,
    pub end: f32,
    /// Nửa cung so với giọng trung bình của người nói. Trống khi không đo được.
    pub tone: Option<f32>,
    /// dB so với chỗ to nhất của câu.
    pub level: f32,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Melody {
    pub beats: Vec<Beat>,
    /// Lúc bắt đầu và kết thúc của từng từ.
    pub words: Vec<(f32, f32)>,
    /// Cao độ ở chỗ dứt lời, theo nửa cung so với giọng trung bình.
    pub ending: Option<f32>,
    /// Chỗ im lặng giữa câu: thứ tự của từ đứng sau, và số giây.
    pub pauses: Vec<(usize, f32)>,
    /// Khoảng cao độ người nói dùng, theo nửa cung.
    pub range: f32,
}

pub(crate) fn is_vowel(phone: usize) -> bool {
    VOWELS.contains(&PHONES[phone])
}

/// Số thứ tự âm tiết của từng âm trong một từ. Phụ âm giữa hai nguyên âm theo âm sau nhiều nhất có thể.
pub fn beats_of(phones: &[usize]) -> Vec<usize> {
    let vowels: Vec<usize> = (0..phones.len()).filter(|i| is_vowel(phones[*i])).collect();
    let starts: Vec<usize> = vowels
        .windows(2)
        .map(|v| {
            let fits = |from: &usize| crate::say::starts(&phones[*from..v[1]].iter().map(|p| PHONES[*p]).collect::<Vec<_>>());
            (v[0] + 1..=v[1]).find(fits).unwrap_or(v[1])
        })
        .collect();
    (0..phones.len()).map(|i| starts.iter().filter(|s| **s <= i).count()).collect()
}

fn median(mut v: Vec<f32>) -> Option<f32> {
    v.sort_by(f32::total_cmp);
    v.get(v.len() / 2).copied()
}

fn portion(v: &[f32], p: f32) -> f32 {
    v.get(((v.len() - 1) as f32 * p) as usize).copied().unwrap_or(0.0)
}

/// Dấu nhấn của từng âm tiết trong phiên âm một từ.
fn marks(ipa: &str) -> Vec<u8> {
    const LETTERS: &str = "ɑæʌɔaɛɝeɪioʊuəɚ";
    const PAIRS: [&str; 5] = ["eɪ", "aɪ", "aʊ", "ɔɪ", "oʊ"];
    let mut out = Vec::new();
    let mut mark = 0;
    let mut rest = ipa;
    while let Some(c) = rest.chars().next() {
        let pair = PAIRS.iter().find(|p| rest.starts_with(**p));
        match c {
            'ˈ' => mark = 1,
            'ˌ' => mark = 2,
            _ if LETTERS.contains(c) => out.push(std::mem::take(&mut mark)),
            _ => {}
        }
        rest = &rest[pair.map_or(c.len_utf8(), |p| p.len())..];
    }
    out
}

/// Những quãng im từ 0,25 giây nằm giữa hai từ.
fn quiet(track: &[Frame], top: f32, words: &[(f32, f32)]) -> Vec<(usize, f32)> {
    let mut out = Vec::new();
    let mut run = 0usize;
    for (i, f) in track.iter().enumerate() {
        if f.level < top - 32.0 {
            run += 1;
            continue;
        }
        let (from, to) = ((i - run) as f32 * TICK, i as f32 * TICK);
        // Bỏ quãng im trước khi mở miệng, và quãng nằm gọn trong một từ.
        let next = words.iter().position(|w| (w.0 + w.1) / 2.0 > to);
        if let Some(w) = next.filter(|w| *w > 0 && run as f32 * TICK >= 0.25 && (words[w - 1].0 + words[w - 1].1) / 2.0 < from) {
            out.push((w, to - from));
        }
        run = 0;
    }
    out
}

/// `phones` là các âm của từng từ theo thứ tự trong `PHONES`, `spans` là khung đầu và cuối của từng âm.
pub fn measure(audio: &[f32], ipa: &str, phones: &[Vec<usize>], spans: &[(usize, usize)]) -> Option<Melody> {
    let track = pitch::track(audio);
    let voiced: Vec<f32> = track.iter().filter_map(|f| f.tone).collect();
    if voiced.len() < 15 || spans.is_empty() {
        return None;
    }
    let middle = median(voiced)?;
    let top = track.iter().map(|f| f.level).fold(f32::MIN, f32::max);
    // Model chỉ sáng ở giữa âm, nên ranh giới hai âm liền nhau lấy ở giữa hai chỗ sáng.
    let edge = |i: usize| -> (f32, f32) {
        let (a, b) = spans[i];
        let from = if i == 0 { a as f32 - 2.0 } else { (spans[i - 1].1 as f32 + a as f32) / 2.0 };
        let to = spans.get(i + 1).map_or(b as f32 + 6.0, |n| (b as f32 + n.0 as f32) / 2.0);
        (from.max(0.0).max(a as f32 - 8.0) * ROW, to.min(b as f32 + 12.0) * ROW)
    };
    let part = |from: f32, to: f32| -> &[Frame] {
        let a = ((from / TICK) as usize).min(track.len());
        &track[a..((to / TICK).ceil() as usize).clamp(a, track.len())]
    };
    let mut beats = Vec::new();
    let mut words = Vec::new();
    let mut at = 0;
    for (w, (list, ipa)) in phones.iter().zip(ipa.trim_matches('/').split(' ')).enumerate() {
        let stress = marks(ipa);
        let vowels: Vec<usize> = (0..list.len()).filter(|k| is_vowel(list[*k])).collect();
        for (n, k) in vowels.iter().enumerate() {
            let (start, end) = edge(at + k);
            let zone = part(start, end);
            let mut tones: Vec<f32> = zone.iter().filter_map(|f| f.tone).collect();
            tones.sort_by(f32::total_cmp);
            beats.push(Beat {
                word: w,
                stress: stress.get(n).copied().unwrap_or(0),
                start,
                end,
                tone: (tones.len() >= 2).then(|| portion(&tones, 0.8) - middle),
                level: zone.iter().map(|f| f.level).fold(-60.0 + top, f32::max) - top,
            });
        }
        if !list.is_empty() {
            words.push((edge(at).0, edge(at + list.len() - 1).1));
        }
        at += list.len();
    }
    let done = beats.last()?.end + 0.3;
    let tail: Vec<f32> = part(done - 0.75, done).iter().filter(|f| f.level > top - 30.0).filter_map(|f| f.tone).collect();
    let ending = tail.len().checked_sub(10).and_then(|n| median(tail[n..].to_vec())).map(|t| t - middle);
    let pauses = quiet(&track, top, &words);
    let mut tones: Vec<f32> = beats.iter().filter_map(|b| b.tone).collect();
    tones.sort_by(f32::total_cmp);
    let range = if tones.is_empty() { 0.0 } else { portion(&tones, 0.9) - portion(&tones, 0.1) };
    Some(Melody { beats, words, ending, pauses, range })
}

/// Độ nổi của một âm tiết: người Mỹ nhấn bằng cách kéo dài là chính, rồi mới tới to và cao.
/// Trọng số học từ câu đọc đúng và câu cố ý nhấn sai.
fn weight(b: &Beat) -> f32 {
    2.4 * (b.end - b.start).max(0.03).ln() + 0.1 * b.level + 0.06 * b.tone.unwrap_or(0.0)
}

// Bốn mốc dưới đây chọn bằng cách đo: giọng Mỹ đọc đúng bị góp ý 5%, người học được chuyên gia khen ngữ điệu 40%, bị chê 83%.
/// Âm tiết nhấn yếu hơn giọng mẫu chừng này thì coi là nhấn sai chỗ.
const MISPLACED: f32 = -1.6;
/// Độ khớp nhịp với giọng mẫu. Hai người bản xứ đọc cùng một câu thường trên 0,8.
const IN_STEP: f32 = 0.5;
/// Dải cao độ hẹp hơn chừng này lần giọng mẫu thì nghe đều đều.
const FLAT: f32 = 0.25;
/// Cuối câu cao hơn giọng trung bình chừng này nửa cung thì nghe như đang hỏi. Quá mức trên là máy đo nhầm.
const RISING: std::ops::Range<f32> = 3.0..8.5;
/// Nghỉ lâu hơn chừng này giây ở chỗ không có dấu câu thì nghe bị ngắt.
const BREAK: f32 = 0.45;
/// Nhiều hơn thì người học không nhớ hết.
const MOST_TIPS: usize = 2;
/// Câu ngắn hơn chừng này âm tiết thì chưa đủ để nói về nhịp.
const SENTENCE: usize = 5;
const ASKS: &str = " what when where who whom whose which why how ";

fn matching(a: &[f32], b: &[f32]) -> f32 {
    let mean = |v: &[f32]| v.iter().sum::<f32>() / v.len() as f32;
    let (ma, mb) = (mean(a), mean(b));
    let (xy, xx, yy) = a.iter().zip(b).fold((0.0, 0.0, 0.0), |(xy, xx, yy), (x, y)| {
        (xy + (x - ma) * (y - mb), xx + (x - ma).powi(2), yy + (y - mb).powi(2))
    });
    xy / f32::sqrt(xx * yy).max(1e-6)
}

/// Lấp chỗ không đo được cao độ bằng âm tiết đứng trước, để vẽ được đường liền.
fn tones(m: &Melody) -> Vec<f32> {
    let mut last = m.beats.iter().find_map(|b| b.tone).unwrap_or(0.0);
    m.beats
        .iter()
        .map(|b| {
            last = b.tone.unwrap_or(last);
            last
        })
        .collect()
}

fn bare(word: &str) -> &str {
    word.trim_matches(|c: char| !c.is_alphanumeric())
}

struct Tip {
    kind: &'static str,
    title: String,
    text: String,
    /// Tóm lại trong một dòng, hiện dưới tên thẻ.
    note: String,
    beats: Vec<usize>,
}

/// So cách nhấn nhá của người học với giọng mẫu đọc cùng câu. `parts` là chữ của từng âm tiết, xếp theo từ.
/// Trả về `None` khi hai bản ghi không cùng số âm tiết.
pub fn compare(text: &str, you: &Melody, sample: &Melody, parts: &[Vec<String>]) -> Option<Value> {
    let words: Vec<&str> = text.split(' ').collect();
    let letters: Vec<&String> = parts.iter().flatten().collect();
    let n = you.beats.len();
    if n < 2 || sample.beats.len() != n || letters.len() != n || words.len() != parts.len() {
        return None;
    }
    let strong: Vec<bool> = you
        .beats
        .iter()
        .map(|b| b.stress == 1 || (parts[b.word].len() == 1 && !(words.len() > 1 && speech::is_light(words[b.word]))))
        .collect();
    let (mine, theirs): (Vec<f32>, Vec<f32>) = (you.beats.iter().map(weight).collect(), sample.beats.iter().map(weight).collect());
    let tips = [stress(&words, you, parts, &mine, &theirs), ending(&words, you, sample, n), flat(you, sample, n), rhythm(&words, you, &strong, &mine, &theirs), pause(&words, you, sample)];
    let tips: Vec<Tip> = tips.into_iter().flatten().take(MOST_TIPS).collect();
    let (a, b) = (tones(you), tones(sample));
    let low = a.iter().chain(&b).copied().fold(f32::MAX, f32::min);
    // Chênh nhau ít hơn 8 nửa cung thì không phóng to, để giọng đều vẫn hiện thành đường phẳng.
    let span = (a.iter().chain(&b).copied().fold(f32::MIN, f32::max) - low).max(8.0);
    let height = |t: f32| ((t - low) / span * 100.0).round() as i64;
    let beats: Vec<Value> = (0..n)
        .map(|i| {
            json!({
                "text": letters[i], "word": you.beats[i].word, "strong": strong[i], "you": height(a[i]), "sample": height(b[i]),
                "off": tips.iter().any(|t| t.beats.contains(&i)),
            })
        })
        .collect();
    let note = tips.first().map_or("", |t| &t.note).to_string();
    let tips: Vec<Value> = tips.iter().map(|t| json!({"kind": t.kind, "title": t.title, "text": t.text})).collect();
    Some(json!({"note": note, "beats": beats, "tips": tips}))
}

/// Từ nhiều âm tiết mà âm nổi nhất không phải trọng âm. Chỉ báo từ lệch nhiều nhất.
fn stress(words: &[&str], you: &Melody, parts: &[Vec<String>], mine: &[f32], theirs: &[f32]) -> Option<Tip> {
    let lead = |v: &[f32], at: usize, all: &[usize]| v[at] - all.iter().filter(|i| **i != at).map(|i| v[*i]).fold(f32::MIN, f32::max);
    let (w, at, other, _) = (0..words.len())
        .filter_map(|w| {
            let all: Vec<usize> = (0..mine.len()).filter(|i| you.beats[*i].word == w).collect();
            let at = *all.iter().find(|i| you.beats[**i].stress == 1).filter(|_| all.len() > 1)?;
            let own = lead(mine, at, &all);
            let off = own - lead(theirs, at, &all);
            let other = all.iter().copied().filter(|i| *i != at).max_by(|a, b| mine[*a].total_cmp(&mine[*b]))?;
            (own < -0.3 && off < MISPLACED).then_some((w, at, other, off))
        })
        .min_by(|a, b| a.3.total_cmp(&b.3))?;
    let first = you.beats.iter().position(|b| b.word == w)?;
    let shown: Vec<String> = parts[w].iter().enumerate().map(|(k, p)| if first + k == at { p.to_uppercase() } else { p.clone() }).collect();
    let light: Vec<String> = parts[w].iter().enumerate().filter(|(k, _)| first + k != at).map(|(_, p)| format!("“{p}”")).collect();
    Some(Tip {
        kind: "stress",
        title: shown.join("-"),
        text: format!("Đọc “{}” to và dài hơn, {} đọc nhẹ.", parts[w][at - first], light.join(" và ")),
        note: format!("Trọng âm của “{}” nằm ở âm thứ {}", bare(words[w]), ["nhất", "hai", "ba", "tư", "năm"].get(at - first).unwrap_or(&"sáu")),
        beats: vec![at, other],
    })
}

/// Câu kể và câu hỏi có từ để hỏi thì hạ giọng ở cuối. Câu hỏi có hay không thì lên hay xuống đều được.
fn ending(words: &[&str], you: &Melody, sample: &Melody, n: usize) -> Option<Tip> {
    let last = words.last()?;
    let open = last.ends_with('?') && !ASKS.contains(&format!(" {} ", bare(words[0]).to_lowercase()));
    let rises = |m: &Melody| m.ending.is_some_and(|e| RISING.contains(&e));
    // Giọng mẫu cũng lên ở câu này thì người học đọc giống mẫu, không có gì để sửa.
    if open || !last.ends_with(['.', '!', '?']) || !rises(you) || rises(sample) {
        return None;
    }
    let text = if last.ends_with('?') {
        format!("Câu hỏi có “{}” thì hạ giọng ở “{}”.", bare(words[0]).to_lowercase(), bare(last))
    } else {
        format!("Câu kể thì hạ giọng ở “{}”. Lên giọng nghe như đang hỏi.", bare(last))
    };
    Some(Tip { kind: "ending", title: "Xuống giọng ở cuối câu".into(), text, note: "Cuối câu đang lên giọng".into(), beats: vec![n - 1] })
}

fn flat(you: &Melody, sample: &Melody, n: usize) -> Option<Tip> {
    (n >= SENTENCE && sample.range > 3.0 && you.range < FLAT * sample.range).then(|| Tip {
        kind: "flat",
        title: "Lên xuống giọng nhiều hơn".into(),
        text: "Bạn đang đọc đều một giọng. Lên cao ở những chỗ có chấm to rồi hạ xuống.".into(),
        note: "Bạn đang đọc đều một giọng".into(),
        beats: Vec::new(),
    })
}

/// Nhịp khác giọng mẫu thì chỉ ra từ lệch nhiều nhất: từ nối đọc nặng, hoặc từ chính đọc nhẹ.
fn rhythm(words: &[&str], you: &Melody, strong: &[bool], mine: &[f32], theirs: &[f32]) -> Option<Tip> {
    let n = mine.len();
    if n < SENTENCE || matching(mine, theirs) >= IN_STEP {
        return None;
    }
    let mean = |v: &[f32]| v.iter().sum::<f32>() / n as f32;
    let (a, b) = (mean(mine), mean(theirs));
    // Dương là đọc sai hướng: chỗ nhẹ lại nặng, hoặc chỗ nặng lại nhẹ. Âm tiết cuối luôn dài nên bỏ qua.
    let wrong = |i: usize| ((mine[i] - a) - (theirs[i] - b)) * if strong[i] { -1.0 } else { 1.0 };
    let one = |i: usize| strong[i] || speech::is_light(words[you.beats[i].word]);
    let at = (0..n - 1).filter(|i| one(*i)).max_by(|x, y| wrong(*x).total_cmp(&wrong(*y))).filter(|i| wrong(*i) > 0.5)?;
    let word = bare(words[you.beats[at].word]);
    let (title, text) = if strong[at] {
        (format!("Nhấn mạnh “{word}”"), "Từ này mang ý chính. Đọc to hơn, dài hơn các từ quanh nó.")
    } else {
        (format!("Đọc lướt “{word}”"), "Từ nối thì đọc nhanh và nhẹ, gần như dính vào từ sau.")
    };
    Some(Tip { kind: if strong[at] { "push" } else { "light" }, title, text: text.into(), note: "Nhịp câu còn khác giọng mẫu".into(), beats: vec![at] })
}

fn pause(words: &[&str], you: &Melody, sample: &Melody) -> Option<Tip> {
    let (w, _) = you
        .pauses
        .iter()
        .filter(|(w, long)| *long >= BREAK && words[w - 1].ends_with(char::is_alphanumeric) && sample.pauses.iter().all(|s| s.0 != *w))
        .max_by(|a, b| a.1.total_cmp(&b.1))?;
    let at = you.beats.iter().position(|b| b.word == *w)?;
    Some(Tip {
        kind: "join",
        title: format!("Nối liền “{} {}”", bare(words[w - 1]), bare(words[*w])),
        text: "Bạn nghỉ giữa hai từ này. Đọc liền một hơi, chỉ nghỉ ở dấu câu.".into(),
        note: "Câu đang bị ngắt giữa chừng".into(),
        beats: vec![at],
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(names: &str) -> Vec<usize> {
        names.split(' ').map(|n| PHONES.iter().position(|p| *p == n).unwrap()).collect()
    }

    /// Mỗi âm tiết: từ, dấu nhấn, độ dài, cao độ.
    fn sung(list: &[(usize, u8, f32, f32)]) -> Melody {
        let mut now = 0.0;
        let beats: Vec<Beat> = list
            .iter()
            .map(|&(word, stress, long, tone)| {
                now += long;
                Beat { word, stress, start: now - long, end: now, tone: Some(tone), level: -6.0 }
            })
            .collect();
        let mut tones: Vec<f32> = list.iter().map(|b| b.3).collect();
        tones.sort_by(f32::total_cmp);
        Melody { beats, range: tones[tones.len() - 1] - tones[0], ..Default::default() }
    }

    fn split(list: &[&[&str]]) -> Vec<Vec<String>> {
        list.iter().map(|w| w.iter().map(|p| p.to_string()).collect()).collect()
    }

    fn kinds(v: &Value) -> Vec<&str> {
        v["tips"].as_array().unwrap().iter().map(|t| t["kind"].as_str().unwrap()).collect()
    }

    /// "We had to put off lunch."
    fn lunch() -> (&'static str, Vec<Vec<String>>, Melody) {
        let m = sung(&[(0, 0, 0.1, 0.0), (1, 0, 0.12, 1.0), (2, 0, 0.06, -1.0), (3, 0, 0.2, 4.0), (4, 0, 0.25, 5.0), (5, 0, 0.3, -3.0)]);
        ("We had to put off lunch.", split(&[&["We"], &["had"], &["to"], &["put"], &["off"], &["lunch"]]), m)
    }

    #[test]
    fn consonants_go_with_the_next_vowel_when_english_allows() {
        assert_eq!(beats_of(&at("D IH S IH ZH AH N")), [0, 0, 1, 1, 2, 2, 2]);
        assert_eq!(beats_of(&at("AH F T ER")), [0, 0, 1, 1]);
        assert_eq!(beats_of(&at("S T")), [0, 0]);
    }

    #[test]
    fn stress_marks_follow_the_vowels() {
        assert_eq!(marks("dɪˈsɪʒən"), [0, 1, 0]);
        assert_eq!(marks("ˈkɑmprəˌmaɪz"), [1, 0, 2]);
    }

    #[test]
    fn stress_on_the_wrong_syllable_is_named() {
        let parts = split(&[&["de", "ci", "sion"]]);
        let right = sung(&[(0, 0, 0.08, 0.0), (0, 1, 0.24, 4.0), (0, 0, 0.12, -2.0)]);
        let wrong = sung(&[(0, 0, 0.26, 4.0), (0, 1, 0.09, 0.0), (0, 0, 0.12, -2.0)]);
        let v = compare("decision", &wrong, &right, &parts).unwrap();
        assert_eq!((&v["tips"][0]["title"], &v["note"]), (&json!("de-CI-sion"), &json!("Trọng âm của “decision” nằm ở âm thứ hai")));
        assert_eq!(v["tips"][0]["text"], "Đọc “ci” to và dài hơn, “de” và “sion” đọc nhẹ.");
        assert!(v["beats"][1]["off"] == true && v["beats"][1]["strong"] == true && v["beats"][2]["off"] == false);
        assert!(kinds(&compare("decision", &right, &right, &parts).unwrap()).is_empty());
    }

    #[test]
    fn a_statement_should_not_end_on_a_rise() {
        let (text, parts, sample) = lunch();
        let mut you = sample.clone();
        you.ending = Some(5.0);
        assert_eq!(kinds(&compare(text, &you, &sample, &parts).unwrap()), ["ending"]);
        assert!(kinds(&compare(text, &you, &you, &parts).unwrap()).is_empty());
        assert!(kinds(&compare("Did we go to that place?", &you, &sample, &parts).unwrap()).is_empty());
        assert_eq!(kinds(&compare("Where did we go to eat?", &you, &sample, &parts).unwrap()), ["ending"]);
    }

    #[test]
    fn a_flat_voice_and_a_long_gap_are_noticed() {
        let (text, parts, sample) = lunch();
        let mut you = sample.clone();
        you.range = 0.5;
        assert_eq!(kinds(&compare(text, &you, &sample, &parts).unwrap()), ["flat"]);
        let mut you = sample.clone();
        you.pauses = vec![(3, 0.8)];
        let v = compare(text, &you, &sample, &parts).unwrap();
        assert_eq!((kinds(&v), &v["tips"][0]["title"]), (vec!["join"], &json!("Nối liền “to put”")));
    }

    #[test]
    fn a_heavy_small_word_is_noticed() {
        let (text, parts, sample) = lunch();
        let mut list = [(0, 0, 0.1, 0.0), (1, 0, 0.12, 1.0), (2, 0, 0.45, 3.0), (3, 0, 0.1, 0.0), (4, 0, 0.1, 0.0), (5, 0, 0.3, -3.0)];
        let v = compare(text, &sung(&list), &sample, &parts).unwrap();
        assert_eq!((kinds(&v), &v["tips"][0]["title"]), (vec!["light"], &json!("Đọc lướt “to”")));
        list[2].2 = 0.06;
        list[4].2 = 0.25;
        list[3].2 = 0.2;
        assert!(kinds(&compare(text, &sung(&list), &sample, &parts).unwrap()).is_empty());
    }

    #[test]
    fn recordings_of_different_length_are_not_compared() {
        let (text, parts, sample) = lunch();
        let mut you = sample.clone();
        you.beats.pop();
        assert!(compare(text, &you, &sample, &parts).is_none());
    }

    #[test]
    fn a_measured_voice_keeps_its_stress_and_height() {
        // Hai âm tiết: thấp và ngắn, rồi cao và dài.
        let tone = |hz: f32, long: f32| (0..(long * 16_000.0) as usize).map(move |i| 0.3 * (std::f32::consts::TAU * hz * i as f32 / 16_000.0).sin());
        let audio: Vec<f32> = tone(120.0, 0.2).chain(tone(180.0, 0.4)).collect();
        let m = measure(&audio, "əˈɔ", &[at("AH AO")], &[(3, 7), (16, 20)]).unwrap();
        assert_eq!(m.beats.iter().map(|b| b.stress).collect::<Vec<_>>(), [0, 1]);
        assert!(m.beats[1].tone.unwrap() - m.beats[0].tone.unwrap() > 5.0, "{m:?}");
        let kept: Melody = serde_json::from_str(&serde_json::to_string(&m).unwrap()).unwrap();
        assert_eq!(kept.beats.len(), 2);
        assert!(measure(&[0.0; 16_000], "əˈɔ", &[at("AH AO")], &[(3, 7), (16, 20)]).is_none());
    }
}
