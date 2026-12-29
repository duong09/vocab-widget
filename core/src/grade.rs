//! Chấm phát âm ngay trên máy: từ xác suất của model âm ra điểm từng âm, từng từ và cả cụm.
//! Thang điểm học từ speechocean762, nơi năm chuyên gia chấm từng âm. Xem `eval/`.

use crate::gop::{Frames, Heard, FEATURES, PHONES};
use crate::melody::{self, Melody};
use crate::{letters, tips};
use serde::Deserialize;
use serde_json::{json, Value};
use std::sync::OnceLock;

/// Điểm tối thiểu để đạt.
pub const PASS_SCORE: i64 = 80;
/// Chỉ ra nhiều hơn chừng này một lượt thì người học không nhớ hết.
const MOST_FIXES: usize = 3;
/// Dưới mức này là sai rõ, đã đạt cả câu vẫn nhắc.
const WRONG_SCORE: i64 = 60;
/// Âm khác phải khớp hơn âm đúng chừng này mới dám nói "bạn đọc thành".
const SURE: f32 = 1.0;
/// Phần "không có âm này" phải hơn chừng này mới dám nói là bị bỏ mất.
const GONE: f32 = 2.0;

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

/// Âm nghe ra thay cho âm đúng: ký hiệu để hiện. Trống khi chưa đủ chắc.
fn instead(h: &Heard) -> Option<&'static str> {
    let (phone, by) = h.instead.filter(|(_, by)| *by > SURE && *by > h.dropped)?;
    IPA.iter().find(|(_, name)| *name == PHONES[phone]).map(|(s, _)| *s).filter(|_| by.is_finite())
}

/// Nói rõ người học đã đọc thế nào, chỉ khi máy nghe ra rõ ràng.
fn said(h: &Heard, last: bool) -> Option<String> {
    if let Some(ipa) = instead(h) {
        return Some(format!("Bạn đọc thành /{ipa}/."));
    }
    let gone = h.dropped > GONE && h.dropped > h.instead.map_or(0.0, |x| x.1) + 1.0;
    gone.then(|| if last { "Bạn bỏ mất âm cuối.".into() } else { "Bạn bỏ mất âm này.".into() })
}

/// Những âm cần sửa, nặng nhất trước, kèm điều nghe được và cách sửa. Đã đạt thì chỉ nhắc âm sai rõ.
/// Bỏ qua từ chỉ có một âm như "I" và "a": người bản xứ đọc lướt nên máy hay chấm thấp dù đọc đúng.
fn fixes(text: &str, words: &[Vec<(&'static str, usize)>], points: &[Vec<i64>], found: &[Heard], ok: bool) -> Vec<Value> {
    let limit = if ok { WRONG_SCORE } else { PASS_SCORE };
    let mut heard = found.iter();
    let mut list: Vec<(i64, &str, &str, Value)> = Vec::new();
    for (word, (sounds, points)) in text.split(' ').zip(words.iter().zip(points)) {
        let word = word.trim_matches(|c: char| !c.is_alphanumeric());
        for (at, ((ipa, _), score)) in sounds.iter().zip(points).enumerate() {
            let Some(h) = heard.next() else { return Vec::new() };
            if *score >= limit || sounds.len() == 1 {
                continue;
            }
            let last = at + 1 == sounds.len();
            list.push((*score, word, ipa, json!({"word": word, "ipa": ipa, "score": score, "tip": tips::tip(ipa, last), "said": said(h, last)})));
        }
    }
    list.sort_by_key(|x| x.0);
    let mut out: Vec<(&str, &str, Value)> = Vec::new();
    for (_, word, ipa, fix) in list {
        // Cùng một âm trong cùng một từ thì nói một lần là đủ.
        if out.len() < MOST_FIXES && out.iter().all(|x| (x.0, x.1) != (word, ipa)) {
            out.push((word, ipa, fix));
        }
    }
    out.into_iter().map(|x| x.2).collect()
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
        "ok": total >= PASS_SCORE, "score": total, "raw": raw, "words": shown, "fixes": fixes(text, &words, &points_by_word, &found, total >= PASS_SCORE), "problem": "",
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

    /// Chấm cụm, hoặc câu ví dụ đầu tiên của nó khi `sentence`.
    fn grade(p: &phrases::Phrase, sentence: bool, logits: &[f32], hidden: &[f32]) -> Value {
        let (text, ipa) = if sentence { (p.sample(0).en, p.sample(0).ipa) } else { (p.text, p.ipa) };
        grade_text(text, ipa, logits, 392, hidden, 1024, &NONE)
    }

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
        let raw = |p| grade(p, false, &l, &h)["raw"].as_f64().unwrap();
        assert!(raw(a) > raw(b) + 0.3, "{} {}", raw(a), raw(b));
    }

    #[test]
    fn a_whole_sentence_can_be_scored() {
        let (a, b) = (phrases::get("t015").unwrap(), phrases::get("v02").unwrap());
        let (l, h) = fake(a.sample(0).ipa);
        let r = grade(a, true, &l, &h);
        assert_eq!(r["words"].as_array().unwrap().len(), a.sample(0).en.split(' ').count());
        let other = grade(b, true, &l, &h);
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
    fn fixes_say_what_was_heard() {
        let fix = |heard: &str| {
            let (l, h) = fake(heard);
            let r = grade_text("I think so.", "aɪ θɪŋk soʊ", &l, 392, &h, 1024, &NONE);
            r["fixes"].as_array().unwrap().iter().find(|f| f["word"] == "think").cloned().unwrap_or_default()
        };
        assert_eq!((&fix("aɪ tɪŋk soʊ")["ipa"], &fix("aɪ tɪŋk soʊ")["said"]), (&json!("θ"), &json!("Bạn đọc thành /t/.")));
        assert_eq!((&fix("aɪ θɪŋ soʊ")["ipa"], &fix("aɪ θɪŋ soʊ")["said"]), (&json!("k"), &json!("Bạn bỏ mất âm cuối.")));
    }

    #[test]
    fn silence_is_reported() {
        let mut l = vec![0.0f32; 392 * 40];
        l.iter_mut().step_by(392).for_each(|x| *x = 12.0);
        let r = grade(phrases::get("v01").unwrap(), false, &l, &vec![0.0; 1024 * 40]);
        assert_ne!(r["problem"], "");
        assert_eq!(r["ok"], false);
    }
}
