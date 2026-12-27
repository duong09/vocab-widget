//! Bộ cụm từ đóng gói sẵn trong thư viện.

use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::{OnceLock, RwLock};

/// Một câu ví dụ. `ipa` có mỗi chữ trong câu một mục, cách nhau bằng khoảng trắng, chỉ để chấm phát âm.
#[derive(Debug, Clone, Copy)]
pub struct Sample {
    pub en: &'static str,
    pub vi: &'static str,
    pub ipa: &'static str,
}

#[derive(Debug, Clone)]
pub struct Phrase {
    pub id: &'static str,
    /// Các danh mục của cụm, cách nhau bằng dấu phẩy. Danh mục đầu là danh mục chính.
    pub topic: &'static str,
    pub kind: &'static str,
    pub level: &'static str,
    pub text: &'static str,
    pub vi: &'static str,
    pub en: &'static str,
    pub ipa: &'static str,
    /// Các câu ví dụ, luôn có ít nhất một. Mỗi lần ôn dùng một câu khác.
    pub samples: Vec<Sample>,
}

impl Phrase {
    pub fn topics(&self) -> impl Iterator<Item = &'static str> {
        self.topic.split(',')
    }

    pub fn sample(&self, n: usize) -> Sample {
        self.samples[n % self.samples.len()]
    }

    /// Nhóm của danh mục chính, dùng để chọn đáp án sai cùng lĩnh vực.
    pub fn group(&self) -> &'static str {
        group_of(self.topic.split(',').next().unwrap_or(self.topic))
    }

    pub fn kind_label(&self) -> &'static str {
        match self.kind {
            "p" => "phrasal verb",
            "i" => "idiom",
            "s" => "mẫu câu",
            "n" => "noun",
            "v" => "verb",
            "a" => "adjective",
            "d" => "adverb",
            _ => "collocation",
        }
    }
}

/// "kid_bed" và "kid_play" cùng thuộc nhóm "kid". Danh mục khác tự là một nhóm.
pub fn group_of(topic: &'static str) -> &'static str {
    topic.split('_').next().unwrap_or(topic)
}

/// Danh mục của các từ người học tự thêm.
pub const OWN: &str = "own";

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct OwnSample {
    pub en: String,
    pub vi: String,
    pub ipa: String,
}

/// Từ người học tự thêm, lưu trong trạng thái chung nên widget cũng dùng được.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Own {
    pub id: String,
    pub kind: String,
    pub level: String,
    pub text: String,
    pub vi: String,
    pub en: String,
    pub ipa: String,
    /// Lời giải thích tiếng Việt: dùng khi nào, sắc thái ra sao.
    pub hint: String,
    pub samples: Vec<OwnSample>,
}

type Registry = RwLock<HashMap<String, (Own, &'static Phrase)>>;

fn registry() -> &'static Registry {
    static R: OnceLock<Registry> = OnceLock::new();
    R.get_or_init(Default::default)
}

/// Cho `get` thấy một từ tự thêm. Chỉ cấp phát lại khi nội dung đổi, nên bộ nhớ không tăng theo số lần gọi.
pub fn register(own: &Own) {
    let same = |m: &HashMap<String, (Own, &'static Phrase)>| m.get(&own.id).is_some_and(|(o, _)| o == own);
    if own.samples.is_empty() || registry().read().is_ok_and(|m| same(&*m)) {
        return;
    }
    fn keep(s: &str) -> &'static str {
        Box::leak(s.to_string().into_boxed_str())
    }
    let samples = own.samples.iter().map(|s| Sample { en: keep(&s.en), vi: keep(&s.vi), ipa: keep(&s.ipa) }).collect();
    let p = Phrase {
        id: keep(&own.id),
        topic: OWN,
        kind: keep(&own.kind),
        level: keep(&own.level),
        text: keep(&own.text),
        vi: keep(&own.vi),
        en: keep(&own.en),
        ipa: keep(&own.ipa),
        samples,
    };
    if let Ok(mut m) = registry().write() {
        let p: &'static Phrase = Box::leak(Box::new(p));
        m.insert(own.id.clone(), (own.clone(), p));
    }
}

static PHRASES: OnceLock<Vec<Phrase>> = OnceLock::new();
static INDEX: OnceLock<HashMap<&'static str, usize>> = OnceLock::new();

pub fn all() -> &'static [Phrase] {
    PHRASES.get_or_init(|| {
        let read = |s: &'static str| -> HashMap<&'static str, &'static str> { s.lines().filter_map(|l| l.split_once('|')).collect() };
        let ipa = read(include_str!("../data/ipa.txt"));
        let sentences = read(include_str!("../data/ipa_cau.txt"));
        // Câu ví dụ thứ hai trở đi, mỗi dòng "mã|câu|dịch". IPA của chúng có mã kèm số thứ tự, như "v01#1".
        let mut more: HashMap<&'static str, Vec<(&'static str, &'static str)>> = HashMap::new();
        for l in include_str!("../data/cau.txt").lines() {
            if let [id, en, vi] = l.split('|').collect::<Vec<&'static str>>()[..] {
                more.entry(id).or_default().push((en, vi));
            }
        }
        include_str!("../data/phrases.txt")
            .lines()
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .filter_map(|l| {
                let f: Vec<&'static str> = l.split('|').collect();
                let [id, topic, kind, level, text, vi, en, example, example_vi] = f[..] else {
                    return None;
                };
                let ipa = ipa.get(id).copied().unwrap_or("");
                let mut samples = vec![Sample { en: example, vi: example_vi, ipa: sentences.get(id).copied().unwrap_or("") }];
                for (n, &(en, vi)) in more.get(id).into_iter().flatten().enumerate() {
                    let ipa = sentences.get(format!("{id}#{}", n + 1).as_str()).copied().unwrap_or("");
                    samples.push(Sample { en, vi, ipa });
                }
                Some(Phrase { id, topic, kind, level, text, vi, en, ipa, samples })
            })
            .collect()
    })
}

pub fn get(id: &str) -> Option<&'static Phrase> {
    let index = INDEX.get_or_init(|| all().iter().enumerate().map(|(i, p)| (p.id, i)).collect());
    index.get(id).map(|i| &all()[*i]).or_else(|| registry().read().ok()?.get(id).map(|(_, p)| *p))
}

pub fn level_rank(level: &str) -> i32 {
    match level {
        "A1" => 0,
        "A2" => 1,
        "B1" => 2,
        "B2" => 3,
        "C1" => 4,
        _ => 5,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn data_is_complete() {
        assert!(all().len() >= 150);
        let ids: std::collections::HashSet<&str> = all().iter().map(|p| p.id).collect();
        assert_eq!(ids.len(), all().len());
        for p in all() {
            assert!(get(p.id).is_some());
            for s in &p.samples {
                assert!(crate::text::find_phrase(s.en, p.text).is_some(), "ví dụ của {} không chứa cụm: {}", p.id, s.en);
                assert!(!s.vi.is_empty() && !s.ipa.is_empty(), "{} thiếu câu dịch hoặc IPA", p.id);
            }
            assert!(p.samples.windows(2).all(|w| w[0].en != w[1].en), "{} lặp câu ví dụ", p.id);
        }
    }

    #[test]
    fn every_phrase_has_ipa() {
        for p in all() {
            assert!(p.ipa.starts_with('/') && !p.ipa.contains('?'), "{} thiếu IPA: {}", p.id, p.ipa);
        }
    }
}
