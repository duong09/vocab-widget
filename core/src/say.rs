//! Phiên âm cho từ người học tự thêm, lấy từ CMU Pronouncing Dictionary. Cùng cách ghép âm với `tools/content.mjs`.

use std::collections::HashMap;

const VOWELS: [(&str, &str); 15] = [
    ("AA", "ɑ"), ("AE", "æ"), ("AH", "ʌ"), ("AO", "ɔ"), ("AW", "aʊ"), ("AY", "aɪ"), ("EH", "ɛ"), ("ER", "ɝ"),
    ("EY", "eɪ"), ("IH", "ɪ"), ("IY", "i"), ("OW", "oʊ"), ("OY", "ɔɪ"), ("UH", "ʊ"), ("UW", "u"),
];
const CONS: [(&str, &str); 24] = [
    ("B", "b"), ("CH", "tʃ"), ("D", "d"), ("DH", "ð"), ("F", "f"), ("G", "ɡ"), ("HH", "h"), ("JH", "dʒ"), ("K", "k"),
    ("L", "l"), ("M", "m"), ("N", "n"), ("NG", "ŋ"), ("P", "p"), ("R", "r"), ("S", "s"), ("SH", "ʃ"), ("T", "t"),
    ("TH", "θ"), ("V", "v"), ("W", "w"), ("Y", "j"), ("Z", "z"), ("ZH", "ʒ"),
];
const WEAK: [(&str, &str); 9] = [
    ("a", "ə"), ("an", "ən"), ("the", "ðə"), ("of", "əv"), ("to", "tə"), ("and", "ənd"), ("for", "fɚ"), ("your", "jɚ"),
    ("from", "frəm"),
];
const ONSETS: &str = "|P R|P L|B R|B L|T R|D R|K R|K L|K W|G R|G L|F R|F L|TH R|SH R|S P|S T|S K|S M|S N|S W|S L|T W|S P R|S T R|S K R|S P L|S K W|P Y|B Y|K Y|M Y|F Y|HH Y|V Y|";

/// Các phụ âm này đứng đầu một âm tiết được không.
pub(crate) fn starts(cons: &[&str]) -> bool {
    if cons.len() < 2 { cons != ["NG"] } else { ONSETS.contains(&format!("|{}|", cons.join(" "))) }
}

fn find(table: &[(&str, &'static str)], key: &str) -> Option<&'static str> {
    table.iter().find(|(k, _)| *k == key).map(|(_, v)| *v)
}

/// Đổi một từ từ mã ARPABET, ví dụ "HH AH0 L OW1", sang IPA có dấu nhấn. Mã lạ thì trả về `None`.
pub fn word_ipa(phones: &str) -> Option<String> {
    struct Syllable<'a> {
        onset: Vec<&'a str>,
        vowel: &'a str,
        stress: char,
        coda: Vec<&'a str>,
    }
    let mut out: Vec<Syllable> = Vec::new();
    let mut cons: Vec<&str> = Vec::new();
    for p in phones.split_whitespace() {
        let Some(stress) = p.chars().last().filter(char::is_ascii_digit) else {
            find(&CONS, p)?;
            cons.push(p);
            continue;
        };
        let mut onset: Vec<&str> = Vec::new();
        while let Some(last) = cons.last() {
            let mut next = vec![*last];
            next.extend(&onset);
            if !starts(&next) {
                break;
            }
            onset = next;
            cons.pop();
        }
        match out.last_mut() {
            Some(s) => s.coda.append(&mut cons),
            None => {
                cons.append(&mut onset);
                onset = std::mem::take(&mut cons);
            }
        }
        out.push(Syllable { onset, vowel: &p[..p.len() - 1], stress, coda: Vec::new() });
    }
    out.last_mut()?.coda.append(&mut cons);
    let single = out.len() == 1;
    let mut text = String::new();
    for s in &out {
        let vowel = match (s.vowel, s.stress) {
            ("AH", '0') => "ə",
            ("ER", '0') => "ɚ",
            (v, _) => find(&VOWELS, v)?,
        };
        if !single {
            text += match s.stress {
                '1' => "ˈ",
                '0' => "",
                _ => "ˌ",
            };
        }
        s.onset.iter().filter_map(|c| find(&CONS, c)).for_each(|c| text += c);
        text += vowel;
        s.coda.iter().filter_map(|c| find(&CONS, c)).for_each(|c| text += c);
    }
    Some(text)
}

/// Chữ thường, bỏ dấu câu hai đầu.
pub(crate) fn clean(w: &str) -> String {
    w.replace(['’', '‘'], "'").trim_matches(|c: char| !c.is_alphanumeric()).to_lowercase()
}

fn pieces(w: &str) -> impl Iterator<Item = &str> {
    w.split('-').filter(|x| !x.is_empty())
}

/// Cách đọc của một chữ, lấy từ một câu đã có phiên âm. Bỏ qua câu có số chữ và số mục phiên âm khác nhau.
pub(crate) fn word_in(text: &str, ipa: &str, word: &str) -> Option<String> {
    let at = text.split_whitespace().position(|w| clean(w) == word)?;
    let said: Vec<&str> = ipa.trim_matches('/').split_whitespace().collect();
    (said.len() == text.split_whitespace().count()).then(|| said[at].to_string())
}

/// Cách đọc của các chữ cần dùng. Từ điển đứng trước, `extra` chỉ bù cho chữ không có trong từ điển.
pub struct Sounds(HashMap<String, String>);

impl Sounds {
    /// `dict` có mỗi dòng một từ: "hello HH AH0 L OW1".
    pub fn new(dict: &str, extra: &[(String, String)], texts: &[&str]) -> Self {
        let mut need: std::collections::HashSet<String> = std::collections::HashSet::new();
        for w in texts.iter().flat_map(|t| t.split_whitespace()).map(clean) {
            need.extend(pieces(&w).map(String::from));
            need.insert(w);
        }
        let mut found = HashMap::new();
        for (w, phones) in extra {
            let w = clean(w);
            if need.contains(&w) {
                if let Some(ipa) = word_ipa(phones) {
                    found.insert(w, ipa);
                }
            }
        }
        for (w, phones) in dict.lines().filter_map(|l| l.split_once(' ')) {
            if need.contains(w) {
                if let Some(ipa) = word_ipa(phones) {
                    found.insert(w.to_string(), ipa);
                }
            }
        }
        Sounds(found)
    }

    /// Đổi cách đọc của vài chữ, bất kể từ điển ghi gì.
    pub fn prefer(mut self, usual: &[(&str, &str)]) -> Self {
        self.0.extend(usual.iter().map(|(w, ipa)| (w.to_string(), ipa.to_string())));
        self
    }

    pub fn get(&self, word: &str) -> Option<String> {
        self.0.get(word).cloned()
    }

    pub fn add(&mut self, word: String, ipa: String) {
        self.0.insert(word, ipa);
    }

    /// Các chữ chưa biết đọc. Chữ có gạch nối thì tính từng phần.
    pub fn missing(&self, text: &str) -> Vec<String> {
        let words: Vec<String> = text.split_whitespace().map(clean).collect();
        words.iter().filter(|w| !self.0.contains_key(*w)).flat_map(|w| pieces(w)).filter(|x| !self.0.contains_key(*x)).map(String::from).collect()
    }

    /// IPA của cả cụm hay cả câu, mỗi chữ một mục. Thiếu một chữ thì để trống, vì chấm phát âm cần đủ.
    pub fn ipa(&self, text: &str) -> String {
        let words: Vec<String> = text.split_whitespace().map(clean).collect();
        let said = |(i, w): (usize, &String)| -> Option<String> {
            if i + 1 < words.len() {
                if let Some(s) = find(&WEAK, w) {
                    return Some(s.to_string());
                }
            }
            if let Some(s) = self.0.get(w) {
                return Some(s.clone());
            }
            let all: Option<String> = pieces(w).map(|x| self.0.get(x).cloned()).collect();
            all.filter(|s| !s.is_empty())
        };
        let all: Option<Vec<String>> = words.iter().enumerate().map(said).collect();
        all.unwrap_or_default().join(" ")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_the_bundled_ipa() {
        assert_eq!(word_ipa("D IH0 S IH1 ZH AH0 N").unwrap(), "dɪˈsɪʒən");
        assert_eq!(word_ipa("P IH1 K N IH2 K").unwrap(), "ˈpɪkˌnɪk");
        assert_eq!(word_ipa("W ER1 K T").unwrap(), "wɝkt");
        assert_eq!(word_ipa("S T R EH1 NG TH").unwrap(), "strɛŋθ");
        assert!(word_ipa("XX AH0").is_none() && word_ipa("").is_none() && word_ipa("S T").is_none());
    }

    #[test]
    fn whole_sentences_need_every_word() {
        let dict = "go G OW1\nstar S T AA1 R\ngazing G EY1 Z IH0 NG\nwe W IY1\nto T UW1\n";
        let s = Sounds::new(dict, &[("zorb".into(), "Z AO1 R B".into()), ("go".into(), "K AH1".into())], &["We go star-gazing.", "to zorb", "go blorp"]);
        assert_eq!(s.ipa("We go star-gazing."), "wi ɡoʊ stɑrˈɡeɪzɪŋ");
        assert_eq!(s.ipa("to zorb"), "tə zɔrb");
        assert_eq!(s.ipa("go blorp"), "");
    }
}
