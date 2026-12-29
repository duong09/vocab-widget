//! Chấm phát âm ngay trên máy: từ xác suất của model âm ra điểm từng âm, từng từ và cả cụm.
//! Thang điểm học từ speechocean762, nơi năm chuyên gia chấm từng âm. Xem `eval/`.

use crate::gop::{Frames, FEATURES, PHONES};
use crate::melody::{self, Melody};
use crate::{letters, phrases::Phrase, tips};
use serde::Deserialize;
use serde_json::{json, Value};
use std::sync::OnceLock;

/// Điểm tối thiểu để đạt.
pub const PASS_SCORE: i64 = 80;
/// Chỉ ra nhiều hơn chừng này một lượt thì người học không nhớ hết.
const MOST_FIXES: usize = 3;

/// Âm trong phiên âm của app, theo thứ tự tìm: ký hiệu hai chữ đứng trước.
const IPA: [(&str, &str); 41] = [
    ("tʃ", "CH"), ("dʒ", "JH"), ("eɪ", "EY"), ("aɪ", "AY"), ("aʊ", "AW"), ("ɔɪ", "OY"), ("oʊ", "OW"),
    ("ɑ", "AA"), ("æ", "AE"), ("ʌ", "AH"), ("ə", "AH"), ("ɔ", "AO"), ("ɛ", "EH"), ("ɝ", "ER"), ("ɚ", "ER"),
    ("ɪ", "IH"), ("i", "IY"), ("ʊ", "UH"), ("u", "UW"), ("b", "B"), ("d", "D"), ("ð", "DH"), ("f", "F"),
    ("ɡ", "G"), ("h", "HH"), ("k", "K"), ("l", "L"), ("m", "M"), ("n", "N"), ("ŋ", "NG"), ("p", "P"),
    ("r", "R"), ("s", "S"), ("ʃ", "SH"), ("t", "T"), ("θ", "TH"), ("v", "V"), ("w", "W"), ("j", "Y"),
    ("z", "Z"), ("ʒ", "ZH"),
];

/// Từ chức năng có vài cách đọc đều đúng, đọc nhẹ hay đọc rõ.
fn variants(word: &str) -> &'static [&'static str] {
    match word {
        "a" => &["ə", "eɪ"],
        "an" => &["ən", "æn"],
        "the" => &["ðə", "ði"],
        "of" => &["əv", "ʌv", "ɑv"],
        "to" => &["tə", "tu", "tɪ"],
        "and" => &["ənd", "ænd", "ən"],
        "for" => &["fɚ", "fɔr"],
        "your" => &["jɚ", "jɔr", "jʊr"],
        "from" => &["frəm", "frʌm"],
        "can" => &["kæn", "kən"],
        "have" => &["hæv", "həv"],
        "has" => &["hæz", "həz"],
        "had" => &["hæd", "həd"],
        "do" => &["du", "də"],
        "was" => &["wʌz", "wɑz"],
        "are" => &["ɑr", "ɚ"],
        "that" => &["ðæt", "ðət"],
        "at" => &["æt", "ət"],
        "as" => &["æz", "əz"],
        "than" => &["ðæn", "ðən"],
        "them" => &["ðɛm", "ðəm"],
        "or" => &["ɔr", "ɚ"],
        "with" => &["wɪð", "wɪθ"],
        "you" => &["ju", "jə"],
        "because" => &["bɪˈkɔz", "bɪˈkʌz"],
        _ => &[],
    }
}

/// Tách phiên âm của một từ thành các âm: ký hiệu để hiện và số thứ tự trong `PHONES`.
fn sounds(ipa: &str) -> Vec<(&'static str, usize)> {
    let mut rest = ipa;
    let mut out = Vec::new();
    while !rest.is_empty() {
        if let Some((s, name)) = IPA.iter().find(|(s, _)| rest.starts_with(s)) {
            out.push((*s, PHONES.iter().position(|p| p == name).unwrap_or(0)));
            rest = &rest[s.len()..];
        } else {
            let mut c = rest.chars();
            c.next();
            rest = c.as_str();
        }
    }
    out
}

#[derive(Deserialize)]
struct Scale {
    /// Ký hiệu của model ứng với từng âm.
    classes: Vec<Vec<usize>>,
    mean: Vec<f32>,
    std: Vec<f32>,
    emean: Vec<f32>,
    basis: Vec<Vec<f32>>,
    scale: Vec<f32>,
    w: Vec<Vec<Vec<f32>>>,
    b: Vec<Vec<f32>>,
    phrase: Vec<f32>,
    /// Các mốc đổi điểm của mạng sang thang 100.
    phone_points: Vec<[f32; 2]>,
    phrase_points: Vec<[f32; 2]>,
}

fn scale() -> &'static Scale {
    static S: OnceLock<Scale> = OnceLock::new();
    S.get_or_init(|| serde_json::from_str(include_str!("../data/scale.json")).expect("scale.json"))
}

fn points(p: &[[f32; 2]], x: f32) -> i64 {
    let Some(k) = p.iter().position(|q| x < q[0]) else { return p.last().map_or(0.0, |q| q[1]).round() as i64 };
    if k == 0 {
        return p[0][1].round() as i64;
    }
    let (a, b) = (p[k - 1], p[k]);
    (a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])).floor() as i64
}

/// Điểm 0 tới 2 của một âm, như chuyên gia chấm.
fn mark(s: &Scale, x: &[f32; FEATURES], phone: usize, hidden: &[f32]) -> f32 {
    let mut v: Vec<f32> = x.iter().zip(s.mean.iter().zip(&s.std)).map(|(x, (m, d))| (x - m) / d).collect();
    v.extend((0..39).map(|i| if i == phone { 1.0 } else { 0.0 }));
    for (row, d) in s.basis.iter().zip(&s.scale) {
        v.push(row.iter().zip(hidden.iter().zip(&s.emean)).map(|(r, (h, m))| r * (h - m)).sum::<f32>() / d);
    }
    let last = s.w.len() - 1;
    for (k, (w, b)) in s.w.iter().zip(&s.b).enumerate() {
        let mut next = b.clone();
        for (x, row) in v.iter().zip(w) {
            for (n, r) in next.iter_mut().zip(row) {
                *n += x * r;
            }
        }
        if k < last {
            next.iter_mut().for_each(|n| *n = n.max(0.0));
        }
        v = next;
    }
    v[0]
}

/// Chọn cách đọc khớp nhất cho các từ chức năng.
fn reading(f: &Frames, text: &str, ipa: &str) -> Vec<Vec<(&'static str, usize)>> {
    let mut words: Vec<Vec<(&'static str, usize)>> = ipa.trim_matches('/').split(' ').map(sounds).collect();
    let flat = |w: &[Vec<(&'static str, usize)>]| w.iter().flatten().map(|s| s.1).collect::<Vec<_>>();
    for (i, word) in text.to_lowercase().split(' ').enumerate() {
        let word = word.trim_matches(|c: char| !c.is_alphanumeric());
        let mut best = f.likelihood(&flat(&words), 0, f.len());
        for v in variants(word) {
            let mut other = words.clone();
            other[i] = sounds(v);
            let l = f.likelihood(&flat(&other), 0, f.len());
            if l > best {
                best = l;
                words = other;
            }
        }
    }
    words
}

/// `logits` và `hidden` là hai đầu ra của model, mỗi khung một hàng. `sentence` là câu ví dụ cần chấm, tính từ 1, còn 0 là chấm cụm.
pub fn grade(p: &Phrase, sentence: usize, logits: &[f32], vocab: usize, hidden: &[f32], dim: usize, voice: &Voice) -> Value {
    let (text, ipa) = match sentence {
        0 => (p.text, p.ipa),
        n => (p.sample(n - 1).en, p.sample(n - 1).ipa),
    };
    grade_text(text, ipa, logits, vocab, hidden, dim, voice)
}

/// Những từ cần sửa, nặng nhất trước, mỗi từ một âm yếu nhất kèm cách sửa.
/// Bỏ qua từ chỉ có một âm như "I" và "a": người bản xứ đọc lướt nên máy hay chấm thấp dù đọc đúng.
fn fixes(text: &str, words: &[Vec<(&'static str, usize)>], points: &[Vec<i64>]) -> Vec<Value> {
    let mut found: Vec<(i64, Value)> = text
        .split(' ')
        .zip(words.iter().zip(points))
        .filter_map(|(word, (sounds, points))| {
            let (at, score) = points.iter().copied().enumerate().min_by_key(|(_, n)| *n)?;
            if score >= PASS_SCORE || sounds.len() == 1 {
                return None;
            }
            let ipa = sounds[at].0;
            let word = word.trim_matches(|c: char| !c.is_alphanumeric());
            Some((score, json!({"word": word, "ipa": ipa, "score": score, "tip": tips::tip(ipa, at + 1 == sounds.len())})))
        })
        .collect();
    found.sort_by_key(|(score, _)| *score);
    found.into_iter().take(MOST_FIXES).map(|(_, v)| v).collect()
}

/// Chấm một câu bất kỳ có sẵn phiên âm. Số chữ của `text` và `ipa` phải bằng nhau.
pub fn grade_text(text: &str, ipa: &str, logits: &[f32], vocab: usize, hidden: &[f32], dim: usize, voice: &Voice) -> Value {
    if ipa.is_empty() {
        return json!({"ok": false, "score": 0, "words": [], "problem": "Phần này chưa có phiên âm nên app không chấm được."});
    }
    let unclear = json!({"ok": false, "score": 0, "words": [], "problem": "Không nghe rõ tiếng bạn. Hãy đọc to hơn, gần micrô hơn."});
    let s = scale();
    let f = Frames::new(logits, vocab, &s.classes, 0);
    if f.is_empty() || f.voiced() < 3 {
        return unclear;
    }
    let words = reading(&f, text, ipa);
    let phones: Vec<usize> = words.iter().flatten().map(|x| x.1).collect();
    let Some(found) = f.features(&phones) else { return unclear };
    let marks: Vec<f32> = found
        .iter()
        .zip(&phones)
        .map(|(heard, phone)| {
            let (a, b) = heard.span;
            let (from, to) = (a.saturating_sub(1), (b + 1).min(f.len()));
            let mut mean = vec![0.0f32; dim];
            for row in hidden[from * dim..to * dim].chunks_exact(dim) {
                mean.iter_mut().zip(row).for_each(|(m, h)| *m += h / (to - from) as f32);
            }
            mark(s, &heard.features, *phone, &mean)
        })
        .collect();
    let mean = |m: &[f32]| m.iter().sum::<f32>() / m.len().max(1) as f32;
    let mut at = 0;
    let mut lowest = f32::MAX;
    let mut points_by_word: Vec<Vec<i64>> = Vec::new();
    let shown: Vec<Value> = text
        .split(' ')
        .zip(&words)
        .map(|(text, sounds)| {
            let m = &marks[at..at + sounds.len()];
            at += sounds.len();
            lowest = lowest.min(mean(m));
            let list: Vec<(String, i64)> =
                sounds.iter().zip(m).map(|(sound, m)| (sound.0.to_string(), points(&s.phone_points, *m))).collect();
            points_by_word.push(list.iter().map(|x| x.1).collect());
            json!({
                "text": text, "missed": false, "score": points(&s.phone_points, mean(m)),
                "parts": letters::parts(text, &list),
                "sounds": list.iter().map(|(s, n)| json!({"ipa": s, "score": n})).collect::<Vec<_>>(),
            })
        })
        .collect();
    let mut sorted = marks.clone();
    sorted.sort_by(f32::total_cmp);
    let low = mean(&sorted[..(sorted.len() / 4).max(1)]);
    let raw = s.phrase[0] * mean(&marks) + s.phrase[1] * low + s.phrase[2] * lowest + s.phrase[3];
    let total = points(&s.phrase_points, raw);
    let spans: Vec<(usize, usize)> = found.iter().map(|h| h.span).collect();
    json!({
        "ok": total >= PASS_SCORE, "score": total, "raw": raw, "words": shown, "fixes": fixes(text, &words, &points_by_word), "problem": "",
        "melody": advice(text, ipa, &words, &spans, voice),
    })
}

/// Bản ghi kèm câu mẫu để góp ý nhấn nhá. Thiếu `sample` thì chỉ chấm âm.
pub struct Voice<'a> {
    pub audio: &'a [f32],
    pub sample: Option<&'a Melody>,
}

/// Đo cách nhấn nhá của giọng mẫu, để so với người học sau đó.
pub fn melody(text: &str, ipa: &str, logits: &[f32], vocab: usize, audio: &[f32]) -> Option<Melody> {
    let f = Frames::new(logits, vocab, &scale().classes, 0);
    if ipa.is_empty() || f.is_empty() {
        return None;
    }
    let phones = numbers(&reading(&f, text, ipa));
    melody::measure(audio, ipa, &phones, &f.align(&phones.concat())?)
}

fn numbers(words: &[Vec<(&'static str, usize)>]) -> Vec<Vec<usize>> {
    words.iter().map(|w| w.iter().map(|s| s.1).collect()).collect()
}

/// Góp ý nhấn nhá, khi đo được cả hai giọng.
fn advice(text: &str, ipa: &str, words: &[Vec<(&'static str, usize)>], spans: &[(usize, usize)], voice: &Voice) -> Option<Value> {
    let phones = numbers(words);
    let you = melody::measure(voice.audio, ipa, &phones, spans)?;
    let parts: Vec<Vec<String>> = text
        .split(' ')
        .zip(words.iter().zip(&phones))
        .map(|(text, (sounds, phones))| letters::syllables(text, &sounds.iter().map(|s| s.0).collect::<Vec<_>>(), &melody::beats_of(phones)))
        .collect();
    melody::compare(text, &you, voice.sample?, &parts)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::phrases;

    #[test]
    fn every_word_has_sounds_that_can_be_scored() {
        for p in phrases::all() {
            for (text, ipa) in p.samples.iter().map(|s| (s.en, s.ipa)).chain([(p.text, p.ipa)]) {
                let words: Vec<_> = ipa.trim_matches('/').split(' ').map(sounds).collect();
                assert_eq!(words.len(), text.split(' ').count(), "{text}");
                for (w, ipa) in words.iter().zip(ipa.trim_matches('/').split(' ')) {
                    let back: String = w.iter().map(|s| s.0).collect();
                    assert_eq!(back, ipa.replace(['ˈ', 'ˌ'], ""), "{text}");
                    assert!(!w.is_empty(), "{text}");
                }
            }
        }
    }

    #[test]
    fn scale_fits_the_network() {
        let s = scale();
        assert_eq!((s.classes.len(), s.mean.len(), s.std.len()), (39, FEATURES, FEATURES));
        assert_eq!(s.w[0].len(), FEATURES + 39 + s.basis.len());
        assert_eq!(s.phrase.len(), 4);
        for p in [&s.phone_points, &s.phrase_points] {
            assert!(p.windows(2).all(|w| w[0][0] < w[1][0] && w[0][1] <= w[1][1]));
        }
    }

    const NONE: Voice = Voice { audio: &[], sample: None };

    /// Bản ghi giả: mỗi âm giữ ba khung.
    fn fake(ipa: &str) -> (Vec<f32>, Vec<f32>) {
        let mut logits = Vec::new();
        let mut row = |token: usize| {
            for _ in 0..3 {
                let mut r = vec![0.0f32; 392];
                r[token] = 14.0;
                logits.extend(r);
            }
        };
        row(0);
        for word in ipa.trim_matches('/').split(' ') {
            for s in sounds(word) {
                row(scale().classes[s.1][0]);
                row(0);
            }
        }
        let hidden = vec![0.0; logits.len() / 392 * 1024];
        (logits, hidden)
    }

    #[test]
    fn right_phrase_beats_another_phrase() {
        let (a, b) = (phrases::get("v01").unwrap(), phrases::get("v02").unwrap());
        let (l, h) = fake(a.ipa);
        let raw = |p| grade(p, 0, &l, 392, &h, 1024, &NONE)["raw"].as_f64().unwrap();
        assert!(raw(a) > raw(b) + 0.3, "{} {}", raw(a), raw(b));
    }

    #[test]
    fn a_whole_sentence_can_be_scored() {
        let (a, b) = (phrases::get("t015").unwrap(), phrases::get("v02").unwrap());
        let (l, h) = fake(a.sample(0).ipa);
        let r = grade(a, 1, &l, 392, &h, 1024, &NONE);
        assert_eq!(r["words"].as_array().unwrap().len(), a.sample(0).en.split(' ').count());
        let other = grade(b, 1, &l, 392, &h, 1024, &NONE);
        assert!(other["raw"].is_null() || r["raw"].as_f64() > other["raw"].as_f64(), "{r} {other}");
    }

    #[test]
    fn a_free_sentence_names_the_words_to_fix() {
        let said = "aɪ ˈjuʒəli drɪŋk ti";
        let (l, h) = fake("aɪ ˈjuʒəli drɪŋk koʊld");
        let good = grade_text("I usually drink tea.", said, &fake(said).0, 392, &fake(said).1, 1024, &NONE);
        let bad = grade_text("I usually drink tea.", said, &l, 392, &h, 1024, &NONE);
        assert_eq!(good["words"].as_array().unwrap().len(), 4);
        assert!(good["raw"].as_f64() > bad["raw"].as_f64());
        let fixes = bad["fixes"].as_array().unwrap();
        assert!((1..=MOST_FIXES).contains(&fixes.len()), "{fixes:?}");
        assert!(fixes.iter().any(|f| f["word"] == "tea" && !f["tip"].as_str().unwrap().is_empty()), "{fixes:?}");
    }

    #[test]
    fn silence_is_reported() {
        let mut l = vec![0.0f32; 392 * 40];
        l.iter_mut().step_by(392).for_each(|x| *x = 12.0);
        let r = grade(phrases::get("v01").unwrap(), 0, &l, 392, &vec![0.0; 1024 * 40], 1024, &NONE);
        assert_ne!(r["problem"], "");
        assert_eq!(r["ok"], false);
    }
}
