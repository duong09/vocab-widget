//! Hội thoại để luyện nói: các bài có sẵn và phần kiểm bài AI soạn trước khi cho học.

use crate::say::Sounds;
use serde_json::{json, Value};
use std::fs;
use std::sync::OnceLock;

/// Số lượt nói của cả hai người trong một bài.
const LINES: std::ops::RangeInclusive<usize> = 6..=12;
/// Câu của người học phải đủ ngắn để nghe một lần là nhắc lại được.
const MINE_WORDS: usize = 12;
const LINE_WORDS: usize = 16;
const TITLE: usize = 40;
/// Chữ có nhiều cách đọc mà từ điển chọn cách ít gặp trong hội thoại. AI được dặn tránh cách còn lại.
const USUAL: [(&str, &str); 9] = [
    ("live", "lɪv"), ("lives", "lɪvz"), ("read", "rid"), ("use", "juz"), ("close", "kloʊz"), ("wi-fi", "ˈwaɪˌfaɪ"),
    ("perfect", "ˈpɝfɪkt"), ("usually", "ˈjuʒəli"), ("every", "ˈɛvri"),
];

fn talks() -> &'static Vec<Value> {
    static T: OnceLock<Vec<Value>> = OnceLock::new();
    T.get_or_init(|| serde_json::from_str(include_str!("../data/talks.json")).expect("talks.json"))
}

pub fn list() -> Value {
    json!({"talks": talks()})
}

/// Gộp khoảng trắng và đổi dấu nháy cong, để số chữ luôn khớp với phiên âm.
fn tidy(v: &Value) -> String {
    v.as_str().unwrap_or("").replace(['’', '‘'], "'").split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Kiểm hội thoại rồi thêm phiên âm cho câu của người học. Lỗi viết bằng tiếng Anh vì được gửi lại cho AI sửa.
pub fn check(req: &Value) -> Value {
    let fail = |m: String| json!({"error": m});
    let lines: Vec<(bool, String, String)> = req["lines"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|l| (l["me"].as_bool().unwrap_or(false), tidy(&l["en"]), tidy(&l["vi"])))
        .collect();
    if !LINES.contains(&lines.len()) {
        return fail(format!("The dialogue has {} lines. It must have {} to {} lines.", lines.len(), LINES.start(), LINES.end()));
    }
    if tidy(&req["title"]).chars().count() > TITLE {
        return fail(format!("The title is longer than {TITLE} characters."));
    }
    if lines.iter().enumerate().any(|(i, l)| l.0 != (i % 2 == 1)) {
        return fail("The partner must speak first, then the two speakers must take turns one line each.".into());
    }
    if let Some((_, en, _)) = lines.iter().find(|l| l.1.is_empty() || l.2.is_empty()) {
        return fail(format!("A line is empty or has no Vietnamese translation: {en}"));
    }
    if let Some((_, en, _)) = lines.iter().find(|l| l.1.split(' ').count() > if l.0 { MINE_WORDS } else { LINE_WORDS }) {
        return fail(format!("This line is too long: {en}"));
    }
    let dict = req["dict"].as_str().and_then(|p| fs::read_to_string(p).ok()).unwrap_or_default();
    let extra: Vec<(String, String)> =
        req["sounds"].as_array().into_iter().flatten().map(|v| (tidy(&v["word"]), tidy(&v["phones"]))).collect();
    let texts: Vec<&str> = lines.iter().map(|l| l.1.as_str()).collect();
    let sounds = Sounds::new(&dict, &extra, &texts).prefer(&USUAL);
    let mut out = Vec::new();
    for (me, en, vi) in &lines {
        let ipa = sounds.ipa(en);
        if *me && ipa.is_empty() {
            return fail(format!("This line has a word, number or symbol that cannot be pronounced from a dictionary: {en}"));
        }
        out.push(json!({"me": me, "en": en, "vi": vi, "ipa": ipa}));
    }
    json!({"lines": out})
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dict() -> std::path::PathBuf {
        let p = std::env::temp_dir().join(format!("tu-dien-{:?}.txt", std::thread::current().id()));
        fs::write(&p, "hi HH AY1\nlet's L EH1 T S\ngo G OW1\n").unwrap();
        p
    }

    fn talk(lines: &[(bool, &str)]) -> Value {
        let lines: Vec<Value> = lines.iter().map(|(me, en)| json!({"me": me, "en": en, "vi": "Chào."})).collect();
        check(&json!({"title": "Chào", "lines": lines, "dict": dict()}))
    }

    #[test]
    fn a_good_talk_gets_sounds_for_every_line_of_the_learner() {
        let t = talk(&[(false, "Hi."), (true, "Let’s  go!"), (false, "Hi."), (true, "Hi."), (false, "Go."), (true, "Go.")]);
        assert_eq!(t["lines"][1]["en"], "Let's go!");
        assert_eq!(t["lines"][1]["ipa"], "lɛts ɡoʊ");
    }

    #[test]
    fn everyday_reading_wins_over_the_dictionary() {
        let sounds = Sounds::new("use Y UW1 S\ni AY1\n", &[], &["I use"]).prefer(&USUAL);
        assert_eq!(sounds.ipa("I use"), "aɪ juz");
    }

    #[test]
    fn bad_talks_say_what_is_wrong() {
        let two = (false, "Hi.");
        let me = (true, "Go.");
        assert!(talk(&[two, me])["error"].as_str().unwrap().contains("lines"));
        assert!(talk(&[me, two, me, two, me, two])["error"].as_str().unwrap().contains("first"));
        assert!(talk(&[two, (true, "Go 5."), two, me, two, me])["error"].as_str().unwrap().contains("Go 5."));
        let long = "go ".repeat(MINE_WORDS + 1);
        assert!(talk(&[two, (true, &long), two, me, two, me])["error"].as_str().unwrap().contains("too long"));
    }

    #[test]
    fn bundled_talks_follow_the_same_rules() {
        let mut ids = std::collections::HashSet::new();
        for t in talks() {
            assert!(ids.insert(t["id"].as_str().unwrap()), "{}", t["id"]);
            assert!(!tidy(&t["icon"]).is_empty());
            let error = check(t)["error"].as_str().unwrap_or("").to_string();
            // Máy kiểm lõi không có từ điển đầy đủ, nên phần phiên âm do tools/content.mjs kiểm.
            assert!(error.is_empty() || error.contains("pronounced"), "{}: {error}", t["id"]);
        }
        assert!(ids.len() >= 20);
    }
}
