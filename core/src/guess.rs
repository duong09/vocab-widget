//! Đoán cách đọc của chữ không có trong từ điển phát âm, để giọng đọc trong app đọc được mọi câu tiếng Anh.
//! Chỉ dùng để đọc mẫu. Chấm phát âm vẫn cần phiên âm chắc chắn trong `say`, không dùng cách đọc đoán ở đây.

use crate::say::{clean, Sounds};

const ONES: [&str; 20] = [
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
    "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
];
const TENS: [&str; 10] = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"];
const UNITS: [(u64, &str); 4] = [(1_000_000_000, "billion"), (1_000_000, "million"), (1_000, "thousand"), (100, "hundred")];
const ORDINALS: [(&str, &str); 7] = [
    ("one", "first"), ("two", "second"), ("three", "third"), ("five", "fifth"), ("eight", "eighth"), ("nine", "ninth"),
    ("twelve", "twelfth"),
];
const SIGNS: [(char, &str); 5] = [('&', "and"), ('+', "plus"), ('=', "equals"), ('@', "at"), ('%', "percent")];
const MONEY: [(char, &str); 3] = [('$', "dollars"), ('€', "euros"), ('£', "pounds")];

/// Chữ cái có dấu, xếp theo chữ gốc.
const MARKED: [(char, &str); 8] = [
    ('a', "àáảãạăằắẳẵặâầấẩẫậäå"), ('e', "èéẻẽẹêềếểễệë"), ('i', "ìíỉĩịîï"), ('o', "òóỏõọôồốổỗộơờớởỡợö"), ('u', "ùúủũụưừứửữựûü"),
    ('y', "ỳýỷỹỵ"), ('d', "đ"), ('c', "ç"),
];

const LETTERS: [&str; 26] = [
    "eɪ", "bi", "si", "di", "i", "ɛf", "dʒi", "eɪtʃ", "aɪ", "dʒeɪ", "keɪ", "ɛl", "ɛm", "ɛn", "oʊ", "pi", "kju", "ɑr", "ɛs", "ti", "ju",
    "vi", "ˈdʌbəlju", "ɛks", "waɪ", "zi",
];
/// Tên viết hoa nhưng đọc như một chữ.
const NAMES: [(&str, &str); 4] = [("covid", "ˈkoʊvɪd"), ("toeic", "ˈtoʊɪk"), ("ielts", "ˈaɪɛlts"), ("vstep", "ˈvistɛp")];

/// Tiền tố ghép vào một chữ đã biết.
const PREFIXES: [(&str, &str); 13] = [
    ("un", "ʌn"), ("re", "ri"), ("non", "nɑn"), ("pre", "pri"), ("mis", "mɪs"), ("dis", "dɪs"), ("de", "di"), ("co", "koʊ"), ("anti", "ænti"),
    ("bio", "baɪoʊ"), ("contra", "kɑntrə"), ("micro", "maɪkroʊ"), ("cyber", "saɪbɚ"),
];

/// Đuôi, chữ cần thêm lại để ra chữ gốc, và âm của đuôi.
const ENDINGS: [(&str, &str, Tail); 17] = [
    ("'s", "", Tail::S), ("'", "", Tail::Same), ("ies", "y", Tail::S), ("s", "", Tail::S), ("es", "", Tail::S), ("ied", "y", Tail::D),
    ("ed", "e", Tail::D), ("ed", "", Tail::D), ("ing", "e", Tail::Is("ɪŋ")), ("ing", "", Tail::Is("ɪŋ")), ("in'", "", Tail::Is("ən")),
    ("ly", "", Tail::Is("li")), ("ness", "", Tail::Is("nəs")), ("less", "", Tail::Is("ləs")), ("er", "e", Tail::Is("ɚ")),
    ("er", "", Tail::Is("ɚ")), ("able", "", Tail::Is("əbəl")),
];

#[derive(Clone, Copy)]
enum Tail {
    Same,
    S,
    D,
    Is(&'static str),
}

/// Cách viết và âm, nhóm chữ dài đứng trước. Âm bắt đầu bằng nguyên âm được tính là một âm tiết.
const SPELLED: [(&str, &str); 62] = [
    ("tion", "ʃən"), ("sion", "ʒən"), ("ture", "tʃɚ"), ("ough", "oʊ"), ("eigh", "eɪ"), ("igh", "aɪ"), ("tch", "tʃ"), ("dge", "dʒ"),
    ("sch", "sk"), ("ph", "f"), ("sh", "ʃ"), ("ch", "tʃ"), ("th", "θ"), ("wh", "w"), ("ck", "k"), ("ng", "ŋ"), ("nk", "ŋk"), ("qu", "kw"),
    ("ee", "i"), ("ea", "i"), ("oo", "u"), ("ou", "aʊ"), ("ow", "oʊ"), ("oi", "ɔɪ"), ("oy", "ɔɪ"), ("ai", "eɪ"), ("ay", "eɪ"),
    ("au", "ɔ"), ("aw", "ɔ"), ("ei", "eɪ"), ("ey", "i"), ("ie", "i"), ("oa", "oʊ"), ("ue", "u"), ("ew", "u"), ("er", "ɚ"), ("ir", "ɚ"),
    ("ur", "ɚ"), ("ar", "ɑr"), ("or", "ɔr"), ("a", "æ"), ("b", "b"), ("c", "k"), ("d", "d"), ("e", "ɛ"), ("f", "f"), ("g", "ɡ"), ("h", "h"),
    ("i", "ɪ"), ("j", "dʒ"), ("k", "k"), ("l", "l"), ("m", "m"), ("n", "n"), ("o", "ɑ"), ("p", "p"), ("q", "k"), ("r", "r"), ("s", "s"),
    ("t", "t"), ("u", "ʌ"), ("v", "v"),
];
const LONG: [(char, &str); 6] = [('a', "eɪ"), ('e', "i"), ('i', "aɪ"), ('o', "oʊ"), ('u', "u"), ('y', "aɪ")];
const VOWELS: &str = "aeiouy";

/// Phiên âm và câu đã viết số, ký hiệu ra chữ. Hai bên có cùng số chữ. `known` là cách đọc đã có trong kho cụm từ.
pub fn read(dict: &str, extra: &[(String, String)], known: impl Fn(&str) -> Option<String>, text: &str) -> (String, String) {
    let spoken = plain(text);
    let mut sounds = Sounds::new(dict, extra, &[&spoken]);
    let missing = sounds.missing(&spoken);
    if !missing.is_empty() {
        let near = missing.iter().flat_map(|w| parts(w)).collect::<Vec<_>>().join(" ");
        let near = Sounds::new(dict, extra, &[&near]);
        let find = |w: &str| known(w).or_else(|| near.get(w));
        let capitals: Vec<String> = spoken.split_whitespace().filter(|w| is_acronym(w)).map(clean).collect();
        for w in missing {
            let ipa = NAMES.iter().find(|(x, _)| *x == w).map(|(_, i)| i.to_string());
            let ipa = ipa.or_else(|| known(&w)).or_else(|| capitals.contains(&w).then(|| letters(&w)));
            let ipa = ipa.or_else(|| derive(&w, &find)).unwrap_or_else(|| spell(&w));
            sounds.add(w, ipa);
        }
    }
    (sounds.ipa(&spoken), spoken)
}

fn is_acronym(w: &str) -> bool {
    let w = w.trim_matches(|c: char| !c.is_alphanumeric());
    (2..=4).contains(&w.len()) && w.chars().all(|c| c.is_ascii_uppercase())
}

// MARK: Viết số và ký hiệu ra chữ

fn fold(c: char) -> char {
    let low = c.to_lowercase().next().unwrap_or(c);
    match MARKED.iter().find(|(_, all)| all.contains(low)) {
        Some((plain, _)) if c.is_uppercase() => plain.to_ascii_uppercase(),
        Some((plain, _)) => *plain,
        None if matches!(c, '’' | '‘') => '\'',
        None => c,
    }
}

/// Câu chỉ còn chữ cái và dấu câu, số và ký hiệu được viết thành chữ.
fn plain(text: &str) -> String {
    let c: Vec<char> = text.chars().map(fold).collect();
    let at = |i: usize| c.get(i).copied().unwrap_or(' ');
    let run = |from: usize, ok: &dyn Fn(usize) -> bool| (from..c.len()).find(|i| !ok(*i)).unwrap_or(c.len());
    let mut out: Vec<String> = Vec::new();
    let mut money: Option<&str> = None;
    let mut i = 0;
    while i < c.len() {
        let here = c[i];
        if here.is_ascii_digit() {
            let inside = |k: usize| at(k).is_ascii_digit() || (matches!(at(k), ',' | '.') && at(k - 1).is_ascii_digit() && at(k + 1).is_ascii_digit());
            let end = run(i, &inside);
            let tail = run(end, &|k| at(k).is_ascii_alphabetic());
            let number: String = c[i..end].iter().collect();
            let ending: String = c[end..tail].iter().collect::<String>().to_lowercase();
            let minutes = i > 1 && at(i - 1) == ':' && at(i - 2).is_ascii_digit();
            let used = matches!(ending.as_str(), "st" | "nd" | "rd" | "th" | "s");
            out.extend(number_words(&number, if used { &ending } else { "" }, minutes, money.is_none()));
            out.extend(money.take().map(|m| (if number == "1" { m.trim_end_matches('s') } else { m }).to_string()));
            i = if used { tail } else { end };
        } else if here.is_ascii_alphabetic() {
            if at(i + 1) == '.' && at(i + 2).is_ascii_alphabetic() && !at(i + 3).is_ascii_alphabetic() {
                // Chữ viết tắt có dấu chấm, ví dụ "p.m." hay "U.S.".
                let end = run(i, &|k| if (k - i) % 2 == 0 { at(k).is_ascii_alphabetic() } else { at(k) == '.' });
                out.extend(c[i..end].iter().filter(|x| **x != '.').map(|x| if x.eq_ignore_ascii_case(&'a') { "ay".into() } else { x.to_string() }));
                i = end;
                continue;
            }
            let end = run(i, &|k| at(k).is_ascii_alphabetic() || (matches!(at(k), '\'' | '-') && at(k + 1).is_ascii_alphabetic()));
            out.push(c[i..end].iter().collect());
            i = end;
        } else {
            let between = here == ':' && i > 0 && at(i - 1).is_ascii_digit() && at(i + 1).is_ascii_digit();
            if ",.!?;:".contains(here) && !between {
                if let Some(last) = out.last_mut() {
                    last.push(here);
                }
            }
            money = MONEY.iter().find(|(s, _)| *s == here).map(|(_, w)| *w).or(money.filter(|_| here == ' '));
            out.extend(SIGNS.iter().find(|(s, _)| *s == here).map(|(_, w)| w.to_string()));
            i += 1;
        }
    }
    out.join(" ")
}

/// `ending` là đuôi viết liền sau số: "st", "th" cho thứ tự, "s" cho thập niên. `year` là số này có thể là một năm.
fn number_words(number: &str, ending: &str, minutes: bool, year: bool) -> Vec<String> {
    let digits = |s: &str| s.bytes().map(|b| ONES[usize::from(b - b'0')].to_string()).collect::<Vec<_>>();
    let year = year && number.len() == 4;
    let number = number.replace(',', "");
    let mut pieces = number.split('.');
    let whole = pieces.next().unwrap_or("");
    let mut out = match whole.parse::<u64>() {
        Ok(0) if minutes => vec!["o'clock".to_string()],
        Ok(n) if minutes && n < 10 => vec!["oh".to_string(), ONES[n as usize].to_string()],
        // Năm đọc thành hai cặp: "twenty twenty-six".
        Ok(n @ (1100..=1999 | 2010..=2099)) if year => {
            let mut said = count(n / 100);
            said.extend(if n % 100 == 0 { vec!["hundred".into()] } else if n % 100 < 10 { vec!["oh".into(), ONES[(n % 100) as usize].into()] } else { count(n % 100) });
            said
        }
        Ok(n) if n < 1_000_000_000_000 && (n == 0 || !whole.starts_with('0')) => count(n),
        _ => digits(whole),
    };
    for piece in pieces {
        out.push("point".into());
        out.extend(digits(piece));
    }
    if let Some(last) = out.last_mut() {
        *last = match ending {
            "" => return out,
            "s" => last.strip_suffix('y').map_or(format!("{last}s"), |x| format!("{x}ies")),
            _ => ORDINALS.iter().find(|(n, _)| n == last).map(|(_, o)| o.to_string())
                .or_else(|| last.strip_suffix('y').map(|x| format!("{x}ieth")))
                .unwrap_or_else(|| format!("{last}th")),
        };
    }
    out
}

fn count(n: u64) -> Vec<String> {
    if n < 20 {
        return vec![ONES[n as usize].into()];
    }
    if let Some((unit, name)) = UNITS.iter().find(|(u, _)| n >= *u) {
        let mut out = count(n / unit);
        out.push(name.to_string());
        out.extend(Some(n % unit).filter(|r| *r > 0).map(count).unwrap_or_default());
        return out;
    }
    let mut out = vec![TENS[(n / 10) as usize].to_string()];
    out.extend(Some(n % 10).filter(|r| *r > 0).map(|r| ONES[r as usize].to_string()));
    out
}

// MARK: Suy từ chữ đã biết

fn stem(w: &str, ending: &str, put: &str) -> Option<String> {
    w.strip_suffix(ending).filter(|s| s.len() > 1).map(|s| format!("{s}{put}"))
}

/// "gaslighted" thành "gaslight", còn "chatted" thành "chat".
fn undoubled(s: &str) -> Option<&str> {
    let b = s.as_bytes();
    let n = b.len();
    (n > 3 && b[n - 1] == b[n - 2] && !VOWELS.contains(b[n - 1] as char)).then(|| &s[..n - 1])
}

fn splits(w: &str) -> impl Iterator<Item = (&str, &str)> {
    // Phần ngắn hơn càng dài thì càng chắc là chữ ghép thật.
    let mut at: Vec<usize> = (3..w.len().saturating_sub(2)).collect();
    at.sort_by_key(|i| std::cmp::Reverse((*i).min(w.len() - i)));
    at.into_iter().map(|i| w.split_at(i))
}

/// Mọi chữ có thể giúp suy ra cách đọc của `w`, để tra từ điển một lượt.
fn parts(w: &str) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    let bases: Vec<String> = ENDINGS.iter().filter_map(|(e, put, _)| stem(w, e, put)).collect();
    for x in bases.iter().map(String::as_str).chain([w]) {
        out.extend(splits(x).flat_map(|(a, b)| [a.to_string(), b.to_string()]));
        out.extend(PREFIXES.iter().filter_map(|(p, _)| x.strip_prefix(p)).map(String::from));
        out.extend(undoubled(x).map(String::from));
        out.push(x.to_string());
    }
    out
}

fn derive(w: &str, find: &dyn Fn(&str) -> Option<String>) -> Option<String> {
    let bent = |known: &dyn Fn(&str) -> Option<String>| {
        ENDINGS.iter().find_map(|(e, put, tail)| Some(add_tail(&known(&stem(w, e, put)?)?, *tail)))
    };
    // Gốc có thật trong từ điển thì chắc hơn gốc phải ghép.
    bent(&|s| find(s).or_else(|| undoubled(s).and_then(find))).or_else(|| joined(w, find)).or_else(|| bent(&|s| joined(s, find)))
}

/// Tiền tố với một chữ, hoặc hai chữ ghép liền như "sandcastle".
fn joined(w: &str, find: &dyn Fn(&str) -> Option<String>) -> Option<String> {
    let strong = |ipa: String| if ipa.contains('ˈ') { ipa } else { format!("ˈ{ipa}") };
    let led = PREFIXES.iter().find_map(|(p, ipa)| {
        let rest = w.strip_prefix(p).filter(|r| r.len() > 3)?;
        Some(format!("ˌ{ipa}{}", strong(find(rest)?)))
    });
    led.or_else(|| splits(w).find_map(|(a, b)| Some(format!("{}{}", strong(find(a)?), strong(find(b)?).replace('ˈ', "ˌ")))))
}

fn add_tail(ipa: &str, tail: Tail) -> String {
    let ends = |set: &str| ipa.ends_with(|c: char| set.contains(c));
    let sound = match tail {
        Tail::Same => "",
        Tail::Is(x) => x,
        Tail::S if ends("szʃʒ") => "əz",
        Tail::S if ends("ptkfθ") => "s",
        Tail::S => "z",
        Tail::D if ends("td") => "əd",
        Tail::D if ends("pkfθsʃ") => "t",
        Tail::D => "d",
    };
    format!("{ipa}{sound}")
}

// MARK: Đọc theo mặt chữ

fn letters(w: &str) -> String {
    let named: Vec<&str> = w.bytes().filter(u8::is_ascii_lowercase).map(|b| LETTERS[usize::from(b - b'a')]).collect();
    // Tên viết tắt nhấn ở chữ cuối: "API" là /ˌeɪˌpiˈaɪ/.
    let last = named.len().saturating_sub(1);
    named.iter().enumerate().map(|(i, n)| if n.contains('ˈ') { n.to_string() } else { format!("{}{n}", if i == last { "ˈ" } else { "ˌ" }) }).collect()
}

/// Đọc theo cách viết thường gặp trong tiếng Anh. Không đúng hết nhưng luôn đọc được.
fn spell(w: &str) -> String {
    let w: String = w.chars().filter(char::is_ascii_lowercase).collect();
    if !w.contains(|c| VOWELS.contains(c)) {
        return letters(&w);
    }
    let c: Vec<char> = w.chars().collect();
    let at = |i: usize| c.get(i).copied().unwrap_or(' ');
    let vowel = |i: usize| VOWELS.contains(at(i));
    let mut out: Vec<&str> = Vec::new();
    let mut i = 0;
    while i < c.len() {
        let soft = matches!(at(i + 1), 'e' | 'i' | 'y');
        let last = i + 1 == c.len();
        // Nguyên âm, một phụ âm, rồi "e" cuối chữ: đọc dài như "cake".
        let long = vowel(i) && !vowel(i + 1) && i + 3 == c.len() && at(i + 2) == 'e';
        let (len, sound) = match at(i) {
            v if long => (1, LONG.iter().find(|(x, _)| *x == v).map_or("", |(_, s)| s)),
            'e' if last && out.iter().any(|s| is_vowel(s)) => (1, ""),
            x if x == at(i + 1) && !vowel(i) => (1, ""),
            'k' if i == 0 && at(1) == 'n' => (1, ""),
            'w' if i == 0 && at(1) == 'r' => (1, ""),
            'c' if soft => (1, "s"),
            'a' if w[i..].starts_with("ation") => (1, "eɪ"),
            'g' if soft && (i == 0 || at(i - 1) != 'g') => (1, "dʒ"),
            'y' if i == 0 && vowel(1) => (1, "j"),
            'y' if last && out.iter().any(|s| is_vowel(s)) => (1, "i"),
            'y' if last => (1, "aɪ"),
            'y' => (1, "ɪ"),
            'o' if last => (1, "oʊ"),
            'i' if last => (1, "i"),
            'a' if last => (1, "ə"),
            'x' if i == 0 => (1, "z"),
            'x' => (1, "ks"),
            'w' if at(i + 1) != 'h' => (1, "w"),
            'z' => (1, "z"),
            _ => {
                let rest = &w[i..];
                SPELLED.iter().find(|(s, _)| rest.starts_with(s)).map_or((1, ""), |(s, ipa)| (s.len(), *ipa))
            }
        };
        out.push(sound);
        i += len;
    }
    // Chữ dài nhấn ở âm tiết thứ ba từ cuối, có đuôi "-tion" hay "-ic" thì nhấn ngay trước đuôi.
    let beats: Vec<usize> = (0..out.len()).filter(|i| is_vowel(out[*i]) || out[*i].ends_with("ən") || out[*i] == "tʃɚ").collect();
    let back = if ["tion", "sion", "ic"].iter().any(|e| w.ends_with(e)) { 2 } else { 3 };
    let stressed = beats.get(beats.len().saturating_sub(back)).copied();
    out.iter().enumerate().map(|(i, s)| if Some(i) == stressed { format!("ˈ{s}") } else { s.to_string() }).collect()
}

fn is_vowel(sound: &str) -> bool {
    sound.starts_with(|c| "æɑɔʌəɛɚɝeɪaioʊu".contains(c))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::speech;

    #[test]
    fn writes_numbers_and_signs_as_words() {
        for (text, want) in [
            ("It costs $1,250.50!", "It costs one thousand two hundred fifty point five zero dollars!"),
            ("Up 50% in 2026, not 1990s.", "Up fifty percent in twenty twenty six, not nineteen nineties."),
            ("the 21st and 50th", "the twenty first and fiftieth"),
            ("Meet at 7:30 p.m. & 8:00.", "Meet at seven thirty p m and eight o'clock."),
            ("Wait — a 20-year plan/idea", "Wait a twenty year plan idea"),
            ("Hoà’s café", "Hoa's cafe"),
            ("$1 or $2000", "one dollar or two thousand dollars"),
            ("in 2005", "in two thousand five"),
        ] {
            assert_eq!(plain(text), want);
        }
    }

    #[test]
    fn works_out_unknown_words() {
        let dict = "sand S AE1 N D\ncastle K AE1 S AH0 L\nclown K L AW1 N\nchat CH AE1 T\nmorbidity M AO0 R B IH1 D AH0 T IY0\nwe W IY1\n";
        let ipa = |t: &str| read(dict, &[], |w| (w == "chatbot").then(|| "ˈtʃætˌbɑt".to_string()), t).0;
        assert_eq!(ipa("sandcastle"), "ˈsændˌkæsəl");
        assert_eq!(ipa("clown's"), "klaʊnz");
        assert_eq!(ipa("chatted"), "tʃætəd");
        assert_eq!(ipa("chatbots"), "ˈtʃætˌbɑts");
        assert_eq!(ipa("comorbidity"), "ˌkoʊmɔrˈbɪdəti");
        assert_eq!(ipa("API"), "ˌeɪˌpiˈaɪ");
        assert_eq!(ipa("We zorb."), "wi zˈɔrb");
        assert_eq!(ipa("blake"), "blˈeɪk");
    }

    #[test]
    fn anything_with_letters_can_be_said() {
        let texts = ["Xqzt", "rhythmically", "Tuan and Hoa", "a", "e", "ye", "w8 4 me", "e.g. this", "wrzyk", "COVID-19", "queueing", "O'Brien's", "50th", "-- hm --", "0.5", "007"];
        for t in texts {
            let (ipa, spoken) = read("", &[], |_| None, t);
            assert!(!speech::parts(&ipa, &spoken).is_empty(), "{t}: {spoken} /{ipa}/");
        }
        for t in ["", "…", "你好"] {
            assert!(read("", &[], |_| None, t).0.is_empty(), "{t}");
        }
    }
}
