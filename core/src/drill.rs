//! Học từ theo nhóm: các vòng của ba cụm đan xen nhau, đáp án sai là những cụm dễ nhầm, và phần lớn phải tự gõ.

use crate::engine::{hash, State};
use crate::levels::single;
use crate::phrases::{self, level_rank, Phrase, Sample, OWN};
use crate::text;
use serde_json::{json, Value};
use std::cmp::Reverse;
use std::collections::BTreeSet;

/// Số cụm trong một nhóm học.
pub const GROUP: usize = 3;
/// Bốn chặng của mỗi cụm, từ nhận ra tới tự nhớ rồi tới đọc.
const STEPS: [&str; 4] = ["choose", "fill", "recall", "speak"];
/// Chữ có ở quá nhiều cụm nên trùng nhau cũng không làm hai cụm dễ nhầm.
const COMMON: [&str; 16] =
    ["a", "an", "the", "be", "is", "of", "to", "and", "your", "my", "his", "her", "or", "that", "something", "someone"];

fn words(s: &str) -> BTreeSet<String> {
    text::tokens(s).into_iter().filter(|w| !COMMON.contains(&w.as_str())).collect()
}

/// Phần chữ trùng nhau, tính theo phần trăm.
fn overlap(a: &BTreeSet<String>, b: &BTreeSet<String>) -> usize {
    a.intersection(b).count() * 100 / a.union(b).count().max(1)
}

/// Hai cụm gần nghĩa hoặc cụm này nằm trong cụm kia thì không đặt cạnh nhau, vì câu hỏi sẽ có hai đáp án đúng.
fn alike(a: &Phrase, b: &Phrase) -> bool {
    let (x, y) = (words(a.text), words(b.text));
    a.vi == b.vi
        || a.en == b.en
        || x.is_subset(&y)
        || y.is_subset(&x)
        || overlap(&words(a.vi), &words(b.vi)) >= 60
        || overlap(&words(a.en), &words(b.en)) >= 50
}

/// Cụm được chọn khi hỏi câu có chỗ trống: câu mà cụm đứng liền nhau, để người học gõ đúng những chữ đã học.
fn sentence(p: &Phrase, from: usize) -> Sample {
    let size = text::tokens(p.text).len();
    (from..from + p.samples.len())
        .map(|n| p.sample(n))
        .find(|x| text::find_phrase(x.en, p.text).is_some_and(|(a, b)| b + 1 - a == size))
        .unwrap_or_else(|| p.sample(from))
}

impl State {
    /// Ba đáp án sai cho `right`. Cụm học cùng nhóm đứng trước, rồi tới cụm chung chữ, cùng lĩnh vực, cùng loại, gần trình độ.
    fn rivals(&self, right: &'static Phrase, mates: &[&'static Phrase], seed: u64) -> Vec<&'static Phrase> {
        let mine = words(right.text);
        let near = |p: &Phrase| {
            4 * mine.intersection(&words(p.text)).count()
                + 3 * usize::from(right.topic == OWN || p.group() == right.group())
                + 2 * usize::from(p.kind == right.kind)
                + usize::from((level_rank(p.level) - level_rank(right.level)).abs() <= 1)
        };
        let mut rest: Vec<&'static Phrase> = phrases::all().iter().collect();
        rest.sort_by_cached_key(|p| (Reverse(near(p)), hash(seed, p.id)));
        let mut out: Vec<&'static Phrase> = Vec::new();
        // Luôn có ít nhất một cụm lạ, để không chọn được bằng cách loại trừ hai cụm vừa xem.
        for p in mates.iter().take(2).copied().chain(rest) {
            if out.len() == 3 {
                break;
            }
            if p.id != right.id && !alike(right, p) && out.iter().all(|o| o.id != p.id && o.text != p.text) {
                out.push(p);
            }
        }
        out
    }

    /// Một câu hỏi. `line` là câu có chỗ trống, `full` là câu đủ, `hint` là câu dịch.
    pub fn round(&self, step: &str, p: &'static Phrase, mates: &[&'static Phrase], from: usize, seed: u64) -> Value {
        let x = sentence(p, from);
        let item = if step == "choose" { single("fill", p, x, self.rivals(p, mates, seed), seed) } else { Value::Null };
        json!({"id": p.id, "step": step, "line": text::blank(x.en, p.text), "full": x.en, "hint": x.vi, "item": item})
    }

    /// Các vòng của một nhóm. Mỗi chặng hỏi đủ các cụm, và bắt đầu từ cụm khác nhau để không cụm nào bị hỏi hai lần liền.
    pub fn drill_json(&self, ids: &[&str], salt: u64, day: i64) -> Value {
        let group: Vec<&'static Phrase> = ids.iter().take(GROUP).filter_map(|id| phrases::get(id)).collect();
        let mut rounds: Vec<Value> = Vec::new();
        for (n, step) in STEPS.iter().enumerate() {
            for i in 0..group.len() {
                let p = group[(i + n) % group.len()];
                if *step == "speak" && p.ipa.is_empty() {
                    continue;
                }
                let mates: Vec<&'static Phrase> = group.iter().filter(|o| o.id != p.id).copied().collect();
                // Thẻ đã cho xem câu đầu, nên câu hỏi dùng các câu sau.
                let from = self.sample_no(p.id, day) + 1 + n;
                rounds.push(self.round(step, p, &mates, from, hash(self.seed ^ salt, step)));
            }
        }
        json!({"rounds": rounds})
    }

    /// Câu hỏi kiểm tra mốc. Hỏi nhớ lại cả cụm trước, vì các câu sau có thể làm lộ đáp án.
    pub fn review_json(&self, id: &str, count: usize, salt: u64, day: i64) -> Value {
        let Some(p) = phrases::get(id) else { return json!({"error": "không có cụm này"}) };
        let step = ["recall", "choose", "fill"][count.min(2)];
        self.round(step, p, &[], self.sample_no(id, day) + count, hash(self.seed ^ salt, id))
    }
}

/// Chấm cụm vừa gõ. Trong câu thì nhận cả dạng chia của câu đó. `near` là sai đúng một chữ cái, được sửa lại mà không tính là quên.
pub fn typed(p: &Phrase, answer: &str, full: &str) -> Value {
    let shape = text::find_phrase(full, p.text).map(|(a, b)| text::tokens(full)[a..=b].join(" "));
    let right: Vec<&str> = [Some(p.text), shape.as_deref()].into_iter().flatten().collect();
    let correct = right.iter().any(|r| text::same_answer(answer, r));
    json!({"correct": correct, "near": !correct && right.iter().any(|r| text::almost(answer, r))})
}

#[cfg(test)]
mod tests {
    use super::*;

    fn state() -> State {
        State { seed: 42, ..Default::default() }
    }

    #[test]
    fn a_group_goes_through_twelve_mixed_rounds() {
        let v = state().drill_json(&["v02", "v10", "v23"], 1, 0);
        let rounds = v["rounds"].as_array().unwrap();
        assert_eq!(rounds.len(), 12);
        assert!(rounds.windows(2).all(|w| w[0]["id"] != w[1]["id"]), "một cụm bị hỏi hai lần liền");
        for id in ["v02", "v10", "v23"] {
            let steps: Vec<&str> = rounds.iter().filter(|r| r["id"] == id).map(|r| r["step"].as_str().unwrap()).collect();
            assert_eq!(steps, STEPS);
        }
        assert_eq!(state().drill_json(&["v02"], 1, 0)["rounds"].as_array().unwrap().len(), 4);
    }

    #[test]
    fn every_phrase_gets_four_different_answers_and_a_real_gap() {
        let s = state();
        for p in phrases::all() {
            let r = s.round("choose", p, &[], 1, 9);
            let options = r["item"]["options"].as_array().unwrap();
            let texts: BTreeSet<&str> = options.iter().map(|o| o["text"].as_str().unwrap()).collect();
            assert_eq!(texts.len(), 4, "{}", p.id);
            assert_eq!(options.iter().filter(|o| o["id"] == p.id).count(), 1);
            assert!(r["line"].as_str().unwrap().contains("____"), "{}", p.id);
            for o in options.iter().filter(|o| o["id"] != p.id) {
                assert!(!alike(p, phrases::get(o["id"].as_str().unwrap()).unwrap()));
            }
        }
    }

    #[test]
    fn wrong_answers_look_like_the_right_one() {
        let s = state();
        let p = phrases::get("v02").unwrap();
        let mine = words(p.text);
        assert!(s.rivals(p, &[], 3).iter().all(|o| !mine.is_disjoint(&words(o.text))));
        let mates = [phrases::get("v10").unwrap(), phrases::get("v23").unwrap()];
        let ids: Vec<&str> = s.rivals(p, &mates, 3).iter().map(|o| o.id).collect();
        assert_eq!((ids[0], ids[1], ids.len()), ("v10", "v23", 3));
    }

    #[test]
    fn typing_accepts_the_form_in_the_sentence_and_forgives_one_letter() {
        let p = phrases::get("v02").unwrap();
        assert_eq!(p.text, "put off");
        let check = |a: &str, full: &str| {
            let v = typed(p, a, full);
            (v["correct"] == true, v["near"] == true)
        };
        assert_eq!(check("Put off", ""), (true, false));
        assert_eq!(check("putting off", "She keeps putting off her visit."), (true, false));
        assert_eq!(check("putting off", ""), (false, false));
        assert_eq!(check("put of", ""), (false, true));
        assert_eq!(check("give up", ""), (false, false));
        assert_eq!(check("", ""), (false, false));
    }

    #[test]
    fn reviews_ask_for_typing_first() {
        let s = state();
        let steps: Vec<Value> = (0..4).map(|n| s.review_json("v02", n, 0, 0)["step"].clone()).collect();
        assert_eq!(steps, ["recall", "choose", "fill", "fill"]);
        assert!(s.review_json("zz", 0, 0, 0)["error"].is_string());
    }
}
