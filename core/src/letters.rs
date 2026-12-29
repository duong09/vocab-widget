//! Ghép chữ cái với âm, để tô màu đúng chỗ đọc sai trong cụm từ.
//! Chỉ cần danh sách âm kèm điểm, nên dùng được với bất kỳ bộ chấm nào.

use serde_json::{json, Value};

/// Các cách viết thường gặp của một âm.
fn spellings(ipa: &str) -> &'static [&'static str] {
    match ipa {
        "b" => &["b", "bb"],
        "d" => &["d", "dd", "ed"],
        "f" => &["f", "ff", "ph", "gh"],
        "ɡ" => &["g", "gg", "gh", "gu"],
        "h" => &["h", "wh"],
        "dʒ" => &["j", "g", "dg", "dge", "d", "ge"],
        "k" => &["k", "c", "ck", "ch", "cc", "q"],
        "l" => &["l", "ll"],
        "m" => &["m", "mm", "mb"],
        "n" => &["n", "nn", "kn", "gn"],
        "ŋ" => &["ng", "n"],
        "p" => &["p", "pp"],
        "r" => &["r", "rr", "wr"],
        "s" => &["s", "ss", "c", "sc", "ce", "se"],
        "ʃ" => &["sh", "ti", "ci", "ssi", "si", "ch", "s"],
        "t" => &["t", "tt", "ed"],
        "θ" | "ð" => &["th"],
        "v" => &["v", "ve", "f"],
        "w" => &["w", "wh", "u", "o"],
        "j" => &["y", "i", "u"],
        "z" => &["z", "s", "zz", "se", "ze", "es"],
        "ʒ" => &["s", "si", "g", "z"],
        "tʃ" => &["ch", "tch", "t"],
        "i" => &["e", "ee", "ea", "y", "ie", "i", "ey", "ei", "eo"],
        "ɪ" => &["i", "y", "e", "a", "ui", "u", "ee", "ea"],
        "ɛ" => &["e", "ea", "a", "ai", "ie"],
        "æ" => &["a", "au"],
        "ɑ" => &["o", "a", "ow", "ea"],
        "ɔ" => &["o", "a", "aw", "au", "ou", "oa", "ough", "augh"],
        "ʊ" => &["u", "oo", "ou", "o"],
        "u" => &["u", "oo", "ou", "o", "oe", "ew", "ue", "ui", "ough"],
        "ʌ" => &["u", "o", "ou", "a", "oo", "oe"],
        "ə" => &["a", "e", "i", "o", "u", "ou", "ai", "ia"],
        "ɝ" | "ɚ" => &["er", "ir", "ur", "or", "ar", "ear", "our", "urr", "re", "r"],
        "eɪ" => &["a", "ai", "ay", "ey", "ei", "ea", "eigh"],
        "aɪ" => &["i", "y", "igh", "ie", "uy", "eye", "ye", "ei"],
        "ɔɪ" => &["oi", "oy"],
        "aʊ" => &["ou", "ow", "ough"],
        "oʊ" => &["o", "ow", "oa", "oe", "ou", "ough"],
        _ => &[],
    }
}

/// Điểm của từng chữ cái trong `word`. Chữ câm mang điểm của âm đứng trước nó.
pub fn scores(word: &str, sounds: &[(String, i64)]) -> Vec<i64> {
    let letters: Vec<char> = word.to_lowercase().chars().collect();
    let (n, m) = (letters.len(), sounds.len());
    if m == 0 || n == 0 {
        return vec![0; n];
    }
    // best[i][j]: cách rẻ nhất để `i` chữ đầu ứng với `j` âm đầu, và bước cuối (số chữ, số âm).
    let mut best = vec![vec![(u32::MAX, 0usize, 0usize); m + 1]; n + 1];
    best[0][0].0 = 0;
    for i in 0..=n {
        for j in 0..=m {
            let cost = best[i][j].0;
            if cost == u32::MAX {
                continue;
            }
            let mut step = |di: usize, dj: usize, c: u32| {
                let to = &mut best[i + di][j + dj];
                if cost + c < to.0 {
                    *to = (cost + c, di, dj);
                }
            };
            if j < m {
                for s in spellings(&sounds[j].0) {
                    let len = s.chars().count();
                    if i + len <= n && s.chars().eq(letters[i..i + len].iter().copied()) {
                        step(len, 1, 0);
                    }
                }
                if i < n {
                    step(1, 1, 5);
                }
                // Âm không có chữ riêng, như /j/ trong "use".
                step(0, 1, 3);
            }
            if i < n {
                if letters[i] == 'x' && j + 2 <= m && matches!(sounds[j].0.as_str(), "k" | "ɡ") {
                    step(1, 2, 0);
                }
                step(1, 0, if !letters[i].is_alphabetic() { 0 } else if letters[i] == 'e' { 1 } else { 2 });
            }
        }
    }
    let mut out: Vec<Option<i64>> = vec![None; n];
    let (mut i, mut j) = (n, m);
    while i > 0 || j > 0 {
        let (_, di, dj) = best[i][j];
        let low = sounds[j - dj..j].iter().map(|s| s.1).min();
        for slot in &mut out[i - di..i] {
            *slot = low;
        }
        i -= di;
        j -= dj;
    }
    // Chữ số không ứng với âm nào, nên cả số mang điểm trung bình của từ.
    let average = sounds.iter().map(|s| s.1).sum::<i64>() / m as i64;
    let first = out.iter().flatten().next().copied().unwrap_or(average);
    let mut last = first;
    out.into_iter()
        .map(|s| {
            last = s.unwrap_or(last);
            last
        })
        .collect()
}

/// Gộp các chữ liền nhau cùng điểm thành từng đoạn để tô màu.
pub fn parts(word: &str, sounds: &[(String, i64)]) -> Vec<Value> {
    let mut out: Vec<(String, i64)> = Vec::new();
    for (c, s) in word.chars().zip(scores(word, sounds)) {
        match out.last_mut() {
            Some(last) if last.1 == s => last.0.push(c),
            _ => out.push((c.to_string(), s)),
        }
    }
    out.into_iter().map(|(text, score)| json!({"text": text, "score": score})).collect()
}

/// Chia chữ của một từ theo âm tiết. `beat[i]` là số thứ tự âm tiết của âm thứ `i`.
pub fn syllables(word: &str, sounds: &[&str], beat: &[usize]) -> Vec<String> {
    let mut out = vec![String::new(); beat.last().map_or(0, |b| b + 1)];
    let marked: Vec<(String, i64)> = sounds.iter().zip(beat).map(|(s, b)| (s.to_string(), *b as i64)).collect();
    let word = word.trim_matches(|c: char| !c.is_alphanumeric());
    for (c, b) in word.chars().zip(scores(word, &marked)) {
        if let Some(part) = out.get_mut(b as usize) {
            part.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Trả về các chữ bị điểm thấp khi chỉ âm thứ `bad` bị sai.
    fn wrong(word: &str, sounds: &str, bad: usize) -> String {
        let list: Vec<(String, i64)> =
            sounds.split(' ').enumerate().map(|(i, s)| (s.to_string(), if i == bad { 10 } else { 95 })).collect();
        word.chars().zip(scores(word, &list)).filter(|(_, s)| *s < 60).map(|(c, _)| c).collect()
    }

    #[test]
    fn a_word_splits_into_spoken_syllables() {
        let cut = |w: &str, s: &str, b: &[usize]| syllables(w, &s.split(' ').collect::<Vec<_>>(), b).join("-");
        assert_eq!(cut("decision,", "d ɪ s ɪ ʒ ə n", &[0, 0, 1, 1, 2, 2, 2]), "de-ci-sion");
        assert_eq!(cut("coffee", "k ɔ f i", &[0, 0, 1, 1]).replace('-', ""), "coffee");
        assert_eq!(cut("rain", "r eɪ n", &[0, 0, 0]), "rain");
    }

    #[test]
    fn marks_the_letters_of_the_wrong_sound() {
        let v = "v æ l ɪ d eɪ ʃ ə n";
        assert_eq!(wrong("validation", v, 0), "v");
        assert_eq!(wrong("validation", v, 6), "ti");
        assert_eq!(wrong("handling", "h æ n d l ɪ ŋ", 6), "ng");
        assert_eq!(wrong("steps", "s t ɛ p s", 4), "s");
        assert_eq!(wrong("conclusion", "k ə n k l u ʒ ə n", 6), "si");
        assert_eq!(wrong("deadline", "d ɛ d l aɪ n", 1), "ea");
        assert_eq!(wrong("teeth", "t i θ", 2), "th");
        assert_eq!(wrong("experience", "ɪ k s p ɪ r i ə n s", 2), "x");
    }

    #[test]
    fn silent_letters_and_marks_follow_the_sound_before() {
        assert_eq!(wrong("make", "m eɪ k", 2), "ke");
        assert_eq!(wrong("don't", "d oʊ n t", 2), "n'");
        assert_eq!(wrong("use", "j u z", 1), "u");
        assert_eq!(wrong("light", "l aɪ t", 1), "igh");
    }

    #[test]
    fn every_letter_gets_a_score() {
        for p in crate::phrases::all() {
            for w in p.text.split(' ') {
                let s = scores(w, &[("k".into(), 50), ("ə".into(), 90)]);
                assert_eq!(s.len(), w.chars().count());
            }
        }
        assert_eq!(scores("a", &[]), vec![0]);
        assert_eq!(scores("40", &[("f".into(), 90), ("i".into(), 70)]), vec![80, 80]);
    }
}
