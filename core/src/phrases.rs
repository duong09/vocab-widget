//! Bộ cụm từ đóng gói sẵn trong thư viện.

use std::collections::HashMap;
use std::sync::OnceLock;

#[derive(Debug, Clone)]
pub struct Phrase {
    pub id: &'static str,
    pub topic: &'static str,
    pub kind: &'static str,
    pub level: &'static str,
    pub text: &'static str,
    pub vi: &'static str,
    pub en: &'static str,
    pub example: &'static str,
    pub example_vi: &'static str,
    pub ipa: &'static str,
}

impl Phrase {
    /// "vstep" hoặc "kid": dùng để chia đều cụm mới giữa hai mục đích.
    pub fn group(&self) -> &'static str {
        self.topic.split('_').next().unwrap_or(self.topic)
    }

    pub fn kind_label(&self) -> &'static str {
        match self.kind {
            "p" => "phrasal verb",
            "i" => "idiom",
            "s" => "mẫu câu",
            _ => "collocation",
        }
    }
}

static PHRASES: OnceLock<Vec<Phrase>> = OnceLock::new();
static INDEX: OnceLock<HashMap<&'static str, usize>> = OnceLock::new();

pub fn all() -> &'static [Phrase] {
    PHRASES.get_or_init(|| {
        let ipa: HashMap<&'static str, &'static str> =
            include_str!("../data/ipa.txt").lines().filter_map(|l| l.split_once('|')).collect();
        include_str!("../data/phrases.txt")
            .lines()
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .filter_map(|l| {
                let f: Vec<&'static str> = l.split('|').collect();
                let [id, topic, kind, level, text, vi, en, example, example_vi] = f[..] else {
                    return None;
                };
                let ipa = ipa.get(id).copied().unwrap_or("");
                Some(Phrase { id, topic, kind, level, text, vi, en, example, example_vi, ipa })
            })
            .collect()
    })
}

pub fn get(id: &str) -> Option<&'static Phrase> {
    let index = INDEX.get_or_init(|| all().iter().enumerate().map(|(i, p)| (p.id, i)).collect());
    index.get(id).map(|i| &all()[*i])
}

pub fn level_rank(level: &str) -> i32 {
    match level {
        "A1" => 0,
        "A2" => 1,
        "B1" => 2,
        "B2" => 3,
        _ => 4,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn data_is_complete() {
        assert_eq!(all().len(), 150);
        for p in all() {
            assert!(get(p.id).is_some());
            assert!(crate::text::find_phrase(p.example, p.text).is_some(), "ví dụ của {} không chứa cụm", p.id);
        }
    }

    #[test]
    fn every_phrase_has_ipa() {
        for p in all() {
            assert!(p.ipa.starts_with('/') && !p.ipa.contains('?'), "{} thiếu IPA: {}", p.id, p.ipa);
        }
    }
}
