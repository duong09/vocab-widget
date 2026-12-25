//! So khớp chữ: tìm cụm trong câu (kể cả khi chia thì), kiểm câu tự viết, so lời nói.

pub fn tokens(s: &str) -> Vec<String> {
    s.replace(['’', '‘'], "'")
        .to_lowercase()
        .split(|c: char| !(c.is_alphanumeric() || c == '\''))
        .map(|w| w.trim_matches('\'').to_string())
        .filter(|w| !w.is_empty())
        .collect()
}

const IRREGULAR: &[(&str, &[&str])] = &[
    ("be", &["am", "is", "are", "was", "were", "been", "being"]),
    ("have", &["has", "had"]),
    ("do", &["does", "did", "done"]),
    ("make", &["made"]),
    ("take", &["took", "taken"]),
    ("give", &["gave", "given"]),
    ("come", &["came"]),
    ("find", &["found"]),
    ("keep", &["kept"]),
    ("meet", &["met"]),
    ("get", &["got", "gotten"]),
    ("spend", &["spent"]),
    ("bring", &["brought"]),
    ("draw", &["drew", "drawn"]),
    ("run", &["ran"]),
    ("lead", &["led"]),
    ("strike", &["struck"]),
    ("break", &["broke", "broken"]),
    ("deal", &["dealt"]),
    ("learn", &["learnt"]),
    ("wake", &["woke", "woken"]),
    ("tell", &["told"]),
    ("say", &["said"]),
    ("hold", &["held"]),
    ("lie", &["lay", "lain", "lying"]),
    ("go", &["went", "gone", "goes"]),
    ("build", &["built"]),
];

const DETERMINERS: &[&str] = &[
    "a", "an", "the", "my", "your", "his", "her", "our", "their", "its", "this", "that", "these", "those", "some",
    "any", "no",
];

fn is_det(w: &str) -> bool {
    DETERMINERS.contains(&w) || w.ends_with("'s")
}

/// `w` có phải là dạng chia của `base` không.
fn same_word(base: &str, w: &str) -> bool {
    if base == w || IRREGULAR.iter().any(|(b, forms)| *b == base && forms.contains(&w)) {
        return true;
    }
    if base.len() < 2 || w.len() < base.len() {
        return false;
    }
    let mut forms = vec![format!("{base}s"), format!("{base}es"), format!("{base}ed"), format!("{base}ing")];
    if let Some(stem) = base.strip_suffix('e') {
        forms.extend([format!("{base}d"), format!("{stem}ing")]);
    }
    if let Some(stem) = base.strip_suffix('y') {
        forms.extend([format!("{stem}ies"), format!("{stem}ied")]);
    }
    if let Some(last) = base.chars().last() {
        forms.extend([format!("{base}{last}ing"), format!("{base}{last}ed")]);
    }
    forms.iter().any(|f| f == w)
}

/// Tìm cụm trong câu. Cho phép chia động từ, đổi mạo từ và chen tối đa 3 từ
/// ("put the meeting off"). Trả về vị trí từ đầu và từ cuối.
pub fn find_tokens(sentence: &[String], phrase: &[String]) -> Option<(usize, usize)> {
    'start: for start in 0..sentence.len() {
        let mut at = start;
        let mut found: Option<(usize, usize)> = None;
        for p in phrase {
            let det = is_det(p);
            let reach = if found.is_none() { 1 } else { 4 };
            let limit = (at + reach).min(sentence.len());
            let hit = (at..limit).find(|&i| if det { is_det(&sentence[i]) } else { same_word(p, &sentence[i]) });
            match hit {
                Some(i) => {
                    found = Some((found.map_or(i, |f| f.0), i));
                    at = i + 1;
                }
                None if det => {}
                None => continue 'start,
            }
        }
        if found.is_some() {
            return found;
        }
    }
    None
}

pub fn find_phrase(sentence: &str, phrase: &str) -> Option<(usize, usize)> {
    find_tokens(&tokens(sentence), &tokens(phrase))
}

/// Thay cụm trong câu ví dụ bằng chỗ trống.
pub fn blank(sentence: &str, phrase: &str) -> String {
    let Some((a, b)) = find_phrase(sentence, phrase) else {
        return sentence.to_string();
    };
    let mut out: Vec<String> = Vec::new();
    let mut n = 0;
    for raw in sentence.split_whitespace() {
        let count = tokens(raw).len();
        if count > 0 && n >= a && n <= b {
            if n == a {
                out.push("____".into());
            }
            if n == b {
                let kept = raw.trim_end_matches(|c: char| c.is_ascii_punctuation() && c != '\'').len();
                if let Some(l) = out.last_mut() {
                    l.push_str(&raw[kept..]);
                }
            }
        } else {
            out.push(raw.to_string());
        }
        n += count;
    }
    out.join(" ")
}

/// Đánh dấu những từ của `a` xuất hiện đúng thứ tự trong `b`.
fn common(a: &[String], b: &[String]) -> Vec<bool> {
    let (n, m) = (a.len(), b.len());
    let mut t = vec![vec![0usize; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            t[i][j] = if a[i] == b[j] { t[i + 1][j + 1] + 1 } else { t[i + 1][j].max(t[i][j + 1]) };
        }
    }
    let mut hit = vec![false; n];
    let (mut i, mut j) = (0, 0);
    while i < n && j < m {
        if a[i] == b[j] {
            hit[i] = true;
            i += 1;
            j += 1;
        } else if t[i + 1][j] >= t[i][j + 1] {
            i += 1;
        } else {
            j += 1;
        }
    }
    hit
}

/// Kiểm câu tự viết ngay trên máy. `None` là đạt.
pub fn sentence_problem(sentence: &str, phrase: &str, example: &str) -> Option<&'static str> {
    let s = tokens(sentence);
    if s.len() < 4 {
        return Some("Câu còn ngắn. Hãy viết ít nhất 4 từ.");
    }
    if find_tokens(&s, &tokens(phrase)).is_none() {
        return Some("Câu chưa dùng cụm này.");
    }
    let ex = tokens(example);
    let same = common(&ex, &s).iter().filter(|x| **x).count();
    if same * 10 >= ex.len().max(s.len()) * 9 {
        return Some("Câu gần giống câu ví dụ. Hãy viết một câu của riêng bạn.");
    }
    None
}

fn spoken(s: &str) -> Vec<String> {
    let mut out = Vec::new();
    for w in tokens(s) {
        let expanded: &[&str] = match w.as_str() {
            "it's" => &["it", "is"],
            "i'm" => &["i", "am"],
            "i'll" => &["i", "will"],
            "let's" | "lets" => &["let", "us"],
            "don't" => &["do", "not"],
            "can't" | "cannot" => &["can", "not"],
            "you're" => &["you", "are"],
            "we're" => &["we", "are"],
            "that's" => &["that", "is"],
            "what's" => &["what", "is"],
            "okay" => &["ok"],
            "television" => &["tv"],
            "1" => &["one"],
            "5" => &["five"],
            "7" => &["seven"],
            "9" => &["nine"],
            "10" => &["ten"],
            _ => {
                out.push(w);
                continue;
            }
        };
        out.extend(expanded.iter().map(|x| x.to_string()));
    }
    out
}

/// So lời iPhone nghe được với câu cần đọc. Cụm phải đủ mọi từ, câu dài cho phép hụt một ít.
pub fn speech(expected: &str, heard: &str, whole_sentence: bool) -> (bool, Vec<String>) {
    let e = spoken(expected);
    let hit = common(&e, &spoken(heard));
    let missing: Vec<String> = e.iter().zip(&hit).filter(|(_, h)| !**h).map(|(w, _)| w.clone()).collect();
    let ok = if e.is_empty() || missing.len() == e.len() {
        false
    } else if whole_sentence {
        missing.len() * 5 <= e.len()
    } else {
        // Mạo từ đọc rất nhẹ nên iPhone hay nghe lẫn a / the.
        missing.iter().all(|w| matches!(w.as_str(), "a" | "an" | "the"))
    };
    (ok, missing)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_inflected_and_split_phrases() {
        assert!(find_phrase("They carried out a survey.", "carry out").is_some());
        assert!(find_phrase("We put the meeting off until Friday.", "put off").is_some());
        assert!(find_phrase("She is making her decision now.", "make a decision").is_some());
        assert!(find_phrase("I was aware of the risk.", "be aware of").is_some());
        assert!(find_phrase("My son brushes his teeth.", "brush your teeth").is_some());
        assert!(find_phrase("We solved the problem.", "solve a problem").is_some());
        assert!(find_phrase("I like cats and dogs.", "put off").is_none());
        assert!(find_phrase("The sun was off.", "put off").is_none());
    }

    #[test]
    fn blanks_the_phrase() {
        assert_eq!(blank("They carried out a survey.", "carry out"), "They ____ a survey.");
        assert_eq!(blank("You won! High five!", "high five"), "You won! ____!");
        assert_eq!(blank("Get rid of it.", "get rid of"), "____ it.");
    }

    #[test]
    fn checks_own_sentence() {
        let ex = "We put off the meeting until Friday.";
        assert!(sentence_problem("I put off my homework again.", "put off", ex).is_none());
        assert!(sentence_problem("Put off.", "put off", ex).is_some());
        assert!(sentence_problem("I like to read books.", "put off", ex).is_some());
        assert!(sentence_problem("We put off the meeting until Friday", "put off", ex).is_some());
    }

    #[test]
    fn compares_speech() {
        assert!(speech("meet a deadline", "Meet the deadline", false).0);
        let (ok, missing) = speech("meet the deadline", "meet the headline", false);
        assert!(!ok);
        assert_eq!(missing, vec!["deadline"]);
        assert!(speech("It's nine. Time for bed.", "it is 9 time for bed", true).0);
        assert!(!speech("She worked late to meet the deadline.", "she walked", true).0);
        assert!(!speech("put off", "", false).0);
    }
}
