//! So khớp chữ: tìm cụm trong câu (kể cả khi chia thì) và tạo chỗ trống.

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
    ("fall", &["fell", "fallen"]),
    ("win", &["won"]),
    ("rise", &["rose", "risen"]),
    ("lay", &["laid"]),
    ("bite", &["bit", "bitten"]),
    ("bear", &["bore", "borne"]),
    ("throw", &["threw", "thrown"]),
    ("leave", &["left"]),
    ("feel", &["felt"]),
    ("put", &["putting"]),
    ("set", &["setting"]),
    ("cut", &["cutting"]),
    ("see", &["saw", "seen"]),
    ("write", &["wrote", "written"]),
    ("eat", &["ate", "eaten"]),
    ("grow", &["grew", "grown"]),
    ("pay", &["paid"]),
    ("sleep", &["slept"]),
    ("read", &["reading"]),
    ("stand", &["stood"]),
    ("lose", &["lost"]),
    ("teach", &["taught"]),
    ("catch", &["caught"]),
    ("speak", &["spoke", "spoken"]),
    ("choose", &["chose", "chosen"]),
    ("sit", &["sat"]),
    ("begin", &["began", "begun"]),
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

/// Người học gõ đúng cụm chưa. Không kể hoa thường, dấu câu, và a, an, the, to ở đầu.
pub fn same_answer(typed: &str, phrase: &str) -> bool {
    let plain = |s: &str| {
        let mut t = tokens(s);
        if t.len() > 1 && ["a", "an", "the", "to"].contains(&t[0].as_str()) {
            t.remove(0);
        }
        t
    };
    !tokens(typed).is_empty() && plain(typed) == plain(phrase)
}

/// Chỉ sai một chữ cái: thiếu, thừa, nhầm, hoặc hai chữ liền nhau đổi chỗ. Cụm quá ngắn thì không tính là gần đúng.
pub fn almost(typed: &str, phrase: &str) -> bool {
    let (a, b): (Vec<char>, Vec<char>) = (tokens(typed).join(" ").chars().collect(), tokens(phrase).join(" ").chars().collect());
    if b.len() < 5 || a.len().abs_diff(b.len()) > 1 {
        return false;
    }
    let head = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let (x, y) = (&a[head..], &b[head..]);
    match (x, y) {
        ([], []) => false,
        ([p, q, r @ ..], [s, t, u @ ..]) if p == t && q == s && r == u => true,
        _ if x.len() == y.len() => x[1..] == y[1..],
        _ if x.len() < y.len() => *x == y[1..],
        _ => x[1..] == *y,
    }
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
    fn typed_answers_ignore_case_marks_and_leading_article() {
        assert!(same_answer("  Vicious circle ", "a vicious circle"));
        assert!(same_answer("to put away.", "put away"));
        assert!(same_answer("Don’t give up", "don't give up"));
        assert!(same_answer("round trip ticket", "a round-trip ticket"));
        assert!(!same_answer("put a way", "put away"));
        assert!(!same_answer("", "a"));
        assert!(crate::phrases::all().iter().all(|p| same_answer(p.text, p.text)));
    }

    #[test]
    fn one_wrong_letter_is_almost_right() {
        for typed in ["prcrastinate", "procrastinatee", "procrostinate", "porcrastinate", "Procrastinat"] {
            assert!(almost(typed, "procrastinate"), "{typed}");
        }
        for typed in ["procrastinate", "", "procrast", "porcrastinat"] {
            assert!(!almost(typed, "procrastinate"), "{typed}");
        }
        assert!(!almost("cat", "car"));
    }

    #[test]
    fn blanks_the_phrase() {
        assert_eq!(blank("They carried out a survey.", "carry out"), "They ____ a survey.");
        assert_eq!(blank("You won! High five!", "high five"), "You won! ____!");
        assert_eq!(blank("Get rid of it.", "get rid of"), "____ it.");
    }
}
