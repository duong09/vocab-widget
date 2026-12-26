//! Đọc kết quả chấm phát âm của Azure: điểm chung, điểm từng từ và từng âm.

use crate::letters;
use serde_json::{json, Value};

/// Điểm tối thiểu để đạt.
pub const PASS_SCORE: i64 = 80;

/// Ký hiệu âm Azure trả về cho tiếng Anh Mỹ, đổi sang IPA.
fn ipa(sound: &str) -> &str {
    match sound {
        "iy" => "i",
        "ih" => "ɪ",
        "ey" => "eɪ",
        "eh" => "ɛ",
        "ae" => "æ",
        "aa" => "ɑ",
        "ao" => "ɔ",
        "uh" => "ʊ",
        "ow" => "oʊ",
        "uw" => "u",
        "ah" => "ʌ",
        "ay" => "aɪ",
        "aw" => "aʊ",
        "oy" => "ɔɪ",
        "ax" => "ə",
        "er" => "ɝ",
        "axr" => "ɚ",
        "ch" => "tʃ",
        "jh" => "dʒ",
        "th" => "θ",
        "dh" => "ð",
        "sh" => "ʃ",
        "zh" => "ʒ",
        "ng" => "ŋ",
        "hh" => "h",
        "y" => "j",
        "g" => "ɡ",
        other => other,
    }
}

/// Điểm nằm thẳng trong mục, hoặc trong `PronunciationAssessment`, tùy phiên bản dịch vụ.
fn field<'a>(v: &'a Value, name: &str) -> &'a Value {
    match &v[name] {
        Value::Null => &v["PronunciationAssessment"][name],
        x => x,
    }
}

fn score(v: &Value, name: &str) -> i64 {
    field(v, name).as_f64().unwrap_or(0.0).round() as i64
}

/// Gộp các chữ liền nhau cùng điểm thành từng đoạn để tô màu.
fn parts(word: &str, sounds: &[(String, i64)], whole: i64, missed: bool) -> Vec<Value> {
    let scores = if missed || sounds.is_empty() {
        vec![whole; word.chars().count()]
    } else {
        letters::scores(word, sounds)
    };
    let mut out: Vec<(String, i64)> = Vec::new();
    for (c, s) in word.chars().zip(scores) {
        match out.last_mut() {
            Some(last) if last.1 == s => last.0.push(c),
            _ => out.push((c.to_string(), s)),
        }
    }
    out.into_iter().map(|(text, score)| json!({"text": text, "score": score})).collect()
}

/// `text` là cụm đang học, dùng để giữ đúng cách viết hoa và dấu.
pub fn read(reply: &str, text: &str) -> Value {
    let fail = |why: &str| json!({"ok": false, "score": 0, "words": [], "problem": why});
    let Ok(v) = serde_json::from_str::<Value>(reply) else {
        return fail("Kết quả chấm không đọc được. Bạn thử lại nhé.");
    };
    let best = &v["NBest"][0];
    if v["RecognitionStatus"] != "Success" || field(best, "PronScore").as_f64().is_none() {
        return fail("Không nghe rõ tiếng bạn. Hãy đọc to hơn, gần micrô hơn.");
    }
    let heard: Vec<&Value> =
        best["Words"].as_array().into_iter().flatten().filter(|w| field(w, "ErrorType") != "Insertion").collect();
    let written: Vec<&str> = text.split_whitespace().collect();
    let words: Vec<Value> = heard
        .iter()
        .enumerate()
        .map(|(i, w)| {
            let missed = field(w, "ErrorType") == "Omission";
            let sounds: Vec<(String, i64)> = w["Phonemes"]
                .as_array()
                .into_iter()
                .flatten()
                .map(|p| (ipa(p["Phoneme"].as_str().unwrap_or("")).to_string(), score(p, "AccuracyScore")))
                .collect();
            let shown = if written.len() == heard.len() { written[i] } else { w["Word"].as_str().unwrap_or("") };
            let whole = if missed { 0 } else { score(w, "AccuracyScore") };
            json!({
                "text": shown, "missed": missed, "score": whole,
                "parts": parts(shown, &sounds, whole, missed),
                "sounds": sounds.iter().map(|(s, n)| json!({"ipa": s, "score": n})).collect::<Vec<_>>(),
            })
        })
        .collect();
    let total = score(best, "PronScore");
    json!({"ok": total >= PASS_SCORE, "score": total, "words": words, "problem": ""})
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_flat_reply() {
        let r = read(
            r#"{"RecognitionStatus":"Success","NBest":[{"PronScore":95.1,"Words":[
            {"Word":"put","AccuracyScore":100.0,"ErrorType":"None","Phonemes":[{"Phoneme":"p","AccuracyScore":100.0},{"Phoneme":"uh","AccuracyScore":61.4}]},
            {"Word":"um","AccuracyScore":10.0,"ErrorType":"Insertion"},
            {"Word":"off","ErrorType":"Omission"}]}]}"#,
            "Put off",
        );
        assert_eq!(r["score"], 95);
        assert_eq!(r["ok"], true);
        assert_eq!(r["words"].as_array().unwrap().len(), 2);
        assert_eq!(r["words"][0]["sounds"][1], json!({"ipa": "ʊ", "score": 61}));
        assert_eq!(r["words"][0]["parts"][0], json!({"text": "P", "score": 100}));
        assert_eq!(r["words"][1]["parts"], json!([{"text": "off", "score": 0}]));
        assert_eq!(r["words"][1]["missed"], true);
        assert_eq!(r["words"][1]["score"], 0);
    }

    #[test]
    fn reads_nested_reply_and_fails_below_80() {
        let r = read(
            r#"{"RecognitionStatus":"Success","NBest":[{"PronunciationAssessment":{"PronScore":79.4},"Words":[
            {"Word":"off","PronunciationAssessment":{"AccuracyScore":70.0,"ErrorType":"Mispronunciation"}}]}]}"#,
            "off",
        );
        assert_eq!(r["score"], 79);
        assert_eq!(r["ok"], false);
        assert_eq!(r["words"][0]["score"], 70);
    }

    #[test]
    fn silence_and_garbage_do_not_pass() {
        for s in [r#"{"RecognitionStatus":"InitialSilenceTimeout"}"#, r#"{"RecognitionStatus":"Success","NBest":[{}]}"#, "x"] {
            let r = read(s, "put off");
            assert_eq!(r["ok"], false);
            assert_ne!(r["problem"], "");
        }
    }
}
