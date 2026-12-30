//! Đổi IPA của app sang mã âm mà model giọng đọc Kokoro hiểu.
//! Kokoro đặt dấu nhấn ngay trước nguyên âm và ghi âm đôi bằng một ký hiệu, bảng mã lấy từ `config.json` của model.

const CODES: [(char, i64); 44] = [
    (',', 3), ('.', 4), ('!', 5), ('?', 6), (';', 1), (':', 2), (' ', 16), ('A', 24), ('I', 25), ('O', 31), ('T', 36), ('W', 39), ('Y', 41),
    ('b', 44), ('d', 46), ('f', 48), ('h', 50), ('i', 51), ('j', 52), ('k', 53), ('l', 54), ('m', 55), ('n', 56), ('p', 58), ('s', 61),
    ('t', 62), ('u', 63), ('v', 64), ('w', 65), ('z', 68), ('ɑ', 69), ('æ', 72), ('ɔ', 76), ('ð', 81), ('ʤ', 82), ('ə', 83), ('ɛ', 86),
    ('ɜ', 87), ('ɡ', 92), ('ɪ', 102), ('ŋ', 112), ('θ', 119), ('ɹ', 123), ('ʃ', 131),
];
const MORE: [(char, i64); 6] = [('ʧ', 133), ('ʊ', 135), ('ʌ', 138), ('ʒ', 147), ('ˈ', 156), ('ˌ', 157)];
const JOINED: [(&str, &str); 10] = [
    ("oʊ", "O"), ("eɪ", "A"), ("aɪ", "I"), ("aʊ", "W"), ("ɔɪ", "Y"), ("dʒ", "ʤ"), ("tʃ", "ʧ"), ("ɝ", "ɜɹ"), ("ɚ", "əɹ"), ("r", "ɹ"),
];
const VOWELS: &str = "ɑæʌɔaɛɝeɪioʊuəɚ";
/// Chữ chức năng không nhấn trong câu. Chữ một âm tiết khác thì nhấn, vì IPA của app không ghi dấu nhấn cho chúng.
const LIGHT: &str = " a an the of to and for your from in on at by with as is are was were be been am do does did has have had can could will would shall should may might must i you he she it we they me him her us them my his its our their that than or but if so there ";

/// Chữ chức năng đọc lướt trong câu, ví dụ "the" hay "with".
pub(crate) fn is_light(word: &str) -> bool {
    let bare: String = word.to_lowercase().chars().filter(|c| c.is_alphanumeric() || *c == '\'').collect();
    !bare.is_empty() && LIGHT.contains(&format!(" {bare} "))
}

fn word(ipa: &str, light: bool) -> String {
    let mut out = String::new();
    let mut mark = if ipa.contains('ˈ') || light { None } else { Some('ˈ') };
    for c in ipa.chars() {
        if c == 'ˈ' || c == 'ˌ' {
            mark = Some(c);
            continue;
        }
        if VOWELS.contains(c) {
            out.extend(mark.take());
        }
        out.push(c);
    }
    for (a, b) in JOINED {
        out = out.replace(a, b);
    }
    flap(&out)
}

/// Âm t giữa hai nguyên âm, sau không nhấn, đọc nhẹ như người Mỹ ("better"). Giữ nguyên t trước "ən" ("button").
fn flap(s: &str) -> String {
    let c: Vec<char> = s.chars().collect();
    let at = |i: usize| c.get(i).copied().unwrap_or(' ');
    (0..c.len())
        .map(|i| {
            let soft = c[i] == 't' && i > 0 && "AIOWYiuɪɛæɑɔʌəɹ".contains(c[i - 1]) && "əɪi".contains(at(i + 1));
            if soft && !(at(i + 1) == 'ə' && at(i + 2) == 'n') { 'T' } else { c[i] }
        })
        .collect()
}

/// Model chỉ nhận tối đa chừng này mã một lần.
const LIMIT: usize = 500;

/// Mã âm của cả câu, chia thành nhiều đoạn khi câu quá dài. Ngắt ở dấu câu, không có thì ngắt giữa hai chữ.
pub fn parts(ipa: &str, text: &str) -> Vec<Vec<i64>> {
    let all = codes(ipa, text);
    let mut rest = &all[..];
    let mut out = Vec::new();
    while rest.len() > LIMIT {
        let last = |ok: fn(&i64) -> bool| rest[..LIMIT].iter().rposition(ok).map(|i| i + 1);
        let cut = last(|c| (3..=6).contains(c)).or_else(|| last(|c| *c == 16)).unwrap_or(LIMIT);
        out.push(rest[..cut].to_vec());
        rest = &rest[cut..];
    }
    if !rest.is_empty() {
        out.push(rest.to_vec());
    }
    out
}

/// Mã âm của cả câu. `text` cho biết dấu câu và chữ nào đọc lướt. Trả về rỗng khi có âm lạ.
fn codes(ipa: &str, text: &str) -> Vec<i64> {
    let ws: Vec<&str> = ipa.trim_matches('/').split(' ').filter(|w| !w.is_empty()).collect();
    let written: Vec<&str> = text.split_whitespace().filter(|w| w.chars().any(char::is_alphanumeric)).collect();
    let paired = written.len() == ws.len();
    let mut said = String::new();
    for (i, w) in ws.iter().enumerate() {
        let t = if paired { written[i] } else { "" };
        if i > 0 {
            said.push(' ');
        }
        // Cụm chỉ có một chữ thì luôn nhấn.
        said += &word(w, ws.len() > 1 && is_light(t));
        said.extend(t.chars().rev().take_while(|c| !c.is_alphanumeric()).filter(|c| ",.!?;:".contains(*c)).last());
    }
    if !said.is_empty() && !said.ends_with(['.', '!', '?']) {
        said.push('.');
    }
    let list: Option<Vec<i64>> =
        said.chars().map(|c| CODES.iter().chain(&MORE).find(|(k, _)| *k == c).map(|(_, n)| *n)).collect();
    list.unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::phrases;

    fn read(ipa: &str, text: &str) -> String {
        codes(ipa, text).iter().map(|n| CODES.iter().chain(&MORE).find(|(_, m)| m == n).unwrap().0).collect()
    }

    #[test]
    fn writes_what_the_voice_expects() {
        assert_eq!(read("/mit ə ˈdɛdlaɪn/", "meet a deadline"), "mˈit ə dˈɛdlIn.");
        assert_eq!(read("wi hæd tə pʊt ɔf ðə ˈpɪkˌnɪk", "We had to put off the picnic!"), "wi hæd tə pˈʊt ˈɔf ðə pˈɪknˌɪk!");
        assert_eq!(read("ˈbɛtɚ leɪt, ðæn ˈnɛvɚ".replace(',', "").as_str(), "Better late, than never."), "bˈɛTəɹ lˈAt, ðæn nˈɛvəɹ.");
        assert_eq!(read("ˈbʌtən", "button"), "bˈʌtən.");
        assert!(codes("", "").is_empty() && codes("xx", "xx").is_empty());
    }

    #[test]
    fn long_text_is_cut_at_punctuation() {
        let (ipa, text) = (["wi ɡoʊ"; 200].join(" "), ["We go."; 200].join(" "));
        let cut = parts(&ipa, &text);
        assert!(cut.len() > 1 && cut.iter().all(|c| c.len() <= LIMIT && c.last() == Some(&4)));
        assert_eq!(cut.concat(), codes(&ipa, &text));
        assert!(parts("", "").is_empty());
    }

    #[test]
    fn every_bundled_phrase_and_example_can_be_said() {
        for p in phrases::all() {
            assert!(p.ipa.is_empty() || !codes(p.ipa, p.text).is_empty(), "{}", p.text);
            for s in &p.samples {
                assert!(s.ipa.is_empty() || !codes(s.ipa, s.en).is_empty(), "{}", s.en);
            }
        }
    }
}
