//! Bộ cụm từ đóng gói sẵn trong thư viện.

use std::collections::HashMap;
use std::sync::OnceLock;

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
    pub example: &'static str,
    pub example_vi: &'static str,
    pub ipa: &'static str,
    /// Phiên âm của câu ví dụ, mỗi chữ trong câu một mục, cách nhau bằng khoảng trắng. Chỉ để chấm phát âm.
    pub example_ipa: &'static str,
}

impl Phrase {
    pub fn topics(&self) -> impl Iterator<Item = &'static str> {
        self.topic.split(',')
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

static PHRASES: OnceLock<Vec<Phrase>> = OnceLock::new();
static INDEX: OnceLock<HashMap<&'static str, usize>> = OnceLock::new();

pub fn all() -> &'static [Phrase] {
    PHRASES.get_or_init(|| {
        let read = |s: &'static str| -> HashMap<&'static str, &'static str> { s.lines().filter_map(|l| l.split_once('|')).collect() };
        let ipa = read(include_str!("../data/ipa.txt"));
        let sentences = read(include_str!("../data/ipa_cau.txt"));
        include_str!("../data/phrases.txt")
            .lines()
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .filter_map(|l| {
                let f: Vec<&'static str> = l.split('|').collect();
                let [id, topic, kind, level, text, vi, en, example, example_vi] = f[..] else {
                    return None;
                };
                let ipa = ipa.get(id).copied().unwrap_or("");
                let example_ipa = sentences.get(id).copied().unwrap_or("");
                Some(Phrase { id, topic, kind, level, text, vi, en, example, example_vi, ipa, example_ipa })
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
