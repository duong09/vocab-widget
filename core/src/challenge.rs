//! Thử thách phát âm: nói đúng liên tiếp được bao nhiêu cụm. Lõi giữ luật chơi, app chỉ lưu lại `Run` giữa các lần mở.
//! Kết quả ở đây không tính vào tiến độ học.

use crate::engine::{hash, State};
use crate::phrases::{self, level_rank, Phrase};
use crate::cap;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

/// Số cụm trong một chặng.
const STAGE: u32 = 5;
/// Từ chặng này (tính từ 0) phải nói cả câu ví dụ.
const SENTENCES: u32 = 2;
/// Không hỏi lại những cụm vừa gặp.
const REMEMBER: usize = 60;

/// Lượt chơi đang dở. Bản lưu thiếu mục nào thì mục đó về mặc định.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Run {
    pub streak: u32,
    pub best: u32,
    /// Kỷ lục trước khi bắt đầu chuỗi này, để biết chuỗi có phá kỷ lục không.
    pub before: u32,
    /// Chặng này còn lần nói lại.
    pub spare: bool,
    /// Cụm đang phải nói. Trống nghĩa là cần chọn cụm mới.
    pub id: String,
    /// Số thứ tự câu ví dụ, tính từ 1. Số 0 là nói cụm.
    pub sentence: usize,
    /// Cụm đã gặp, mới nhất ở cuối.
    pub seen: Vec<String>,
}

impl Default for Run {
    fn default() -> Self {
        Self { streak: 0, best: 0, before: 0, spare: true, id: String::new(), sentence: 0, seen: Vec::new() }
    }
}

fn read(req: &Value) -> Run {
    serde_json::from_value(req["run"].clone()).unwrap_or_default()
}

/// Câu ví dụ ngắn nhất có phiên âm, kèm số thứ tự tính từ 1.
fn sentence(p: &Phrase) -> Option<usize> {
    (0..p.samples.len()).filter(|i| !p.samples[*i].ipa.is_empty()).min_by_key(|i| p.samples[*i].en.split(' ').count()).map(|i| i + 1)
}

/// Phần phải nói của `run`. Trống khi cụm không còn trong kho hoặc không chấm được.
fn item(run: &Run) -> Option<Value> {
    let p = phrases::get(&run.id)?;
    let (text, vi, ipa) = match run.sentence.checked_sub(1) {
        None => (p.text, cap(p.vi), p.ipa),
        Some(n) => p.samples.get(n).map(|s| (s.en, s.vi.to_string(), s.ipa))?,
    };
    (!ipa.is_empty()).then(|| json!({"id": p.id, "sentence": run.sentence, "text": text, "vi": vi, "ipa": ipa.trim_matches('/')}))
}

impl State {
    /// Chặng 1 lấy cụm đúng trình độ, chặng 2 khó hơn một bậc. Từ chặng 3 nói cả câu, bắt đầu lại từ trình độ của người học rồi khó dần.
    fn dare(&self, run: &mut Run, salt: u64) {
        let stage = run.streak / STAGE;
        let whole = stage >= SENTENCES;
        let harder = if whole { stage - SENTENCES } else { stage };
        let target = level_rank(&self.level) + harder.min(5) as i32;
        let can = |p: &&'static Phrase| if whole { sentence(p).is_some() } else { !p.ipa.is_empty() };
        let best = |topics: bool| {
            phrases::all()
                .iter()
                .filter(|p| can(p))
                .filter(|p| !topics || self.in_topics(p))
                .min_by_key(|p| (run.seen.iter().any(|s| s == p.id), (level_rank(p.level) - target).abs(), hash(salt, p.id)))
        };
        let Some(p) = best(true).or_else(|| best(false)) else { return };
        run.id = p.id.to_string();
        run.sentence = if whole { sentence(p).unwrap_or(0) } else { 0 };
        run.seen.retain(|s| s != p.id);
        run.seen.push(p.id.to_string());
        let extra = run.seen.len().saturating_sub(REMEMBER);
        run.seen.drain(..extra);
    }

    /// Cụm đang dở, hoặc cụm mới khi cụm trước đã xong.
    pub fn challenge(&self, req: &Value) -> Value {
        let mut run = read(req);
        if item(&run).is_none() {
            self.dare(&mut run, req["salt"].as_u64().unwrap_or(0));
        }
        json!({"item": item(&run), "run": run})
    }
}

/// Ghi kết quả một lần nói. Lần không nghe rõ thì app không gọi tới đây.
pub fn score(req: &Value) -> Value {
    let mut run = read(req);
    if !req["ok"].as_bool().unwrap_or(false) {
        if run.spare {
            run.spare = false;
            return json!({"end": "retry", "streak": run.streak, "run": run});
        }
        let (streak, before) = (run.streak, run.before);
        let next = Run { best: run.best, before: run.best, seen: run.seen, ..Default::default() };
        return json!({"end": "over", "streak": streak, "before": before, "run": next});
    }
    run.streak += 1;
    run.best = run.best.max(run.streak);
    run.id.clear();
    run.sentence = 0;
    let through = run.streak.is_multiple_of(STAGE);
    run.spare |= through;
    json!({"end": if through { "stage" } else { "passed" }, "streak": run.streak, "run": run})
}

#[cfg(test)]
mod tests {
    use super::*;

    fn learner() -> State {
        State { level: "B1".into(), ..Default::default() }
    }

    fn next(s: &State, run: &Value, salt: u64) -> Value {
        s.challenge(&json!({"run": run, "salt": salt}))
    }

    /// Nói đúng `n` cụm liên tiếp, trả về các cụm đã hỏi và lượt chơi sau đó.
    fn climb(s: &State, n: u64) -> (Vec<Value>, Value) {
        let (mut run, mut items) = (Value::Null, Vec::new());
        for k in 0..n {
            let v = next(s, &run, k);
            items.push(v["item"].clone());
            run = score(&json!({"run": v["run"], "ok": true}))["run"].clone();
        }
        (items, run)
    }

    #[test]
    fn stages_get_harder_then_ask_for_sentences() {
        let (items, run) = climb(&learner(), 15);
        let level = |v: &Value| phrases::get(v["id"].as_str().unwrap()).unwrap().level;
        assert!(items[..5].iter().all(|v| level(v) == "B1" && v["sentence"] == 0));
        assert!(items[5..10].iter().all(|v| level(v) == "B2" && v["sentence"] == 0));
        for v in &items[10..] {
            let p = phrases::get(v["id"].as_str().unwrap()).unwrap();
            assert_eq!(v["text"], p.sample(v["sentence"].as_u64().unwrap() as usize - 1).en);
            assert!(!v["ipa"].as_str().unwrap().is_empty());
        }
        assert_eq!((&run["streak"], &run["best"]), (&json!(15), &json!(15)));
    }

    #[test]
    fn nothing_repeats_within_a_run() {
        let (items, _) = climb(&learner(), 60);
        let ids: std::collections::HashSet<_> = items.iter().map(|v| v["id"].as_str().unwrap()).collect();
        assert_eq!(ids.len(), 60);
    }

    #[test]
    fn leaving_keeps_the_same_phrase() {
        let s = learner();
        let a = next(&s, &Value::Null, 1);
        assert_eq!(next(&s, &a["run"], 2), a);
        let missed = score(&json!({"run": a["run"], "ok": false}));
        assert_eq!(next(&s, &missed["run"], 3)["item"], a["item"]);
    }

    #[test]
    fn one_spare_try_per_stage_then_the_run_ends() {
        let s = learner();
        let (_, run) = climb(&s, 3);
        let v = next(&s, &run, 9);
        let first = score(&json!({"run": v["run"], "ok": false}));
        assert_eq!((&first["end"], &first["streak"], &first["run"]["spare"]), (&json!("retry"), &json!(3), &json!(false)));
        // Nói lại đúng, qua chặng thì có lại lần nói lại.
        let mut run = first["run"].clone();
        for end in ["passed", "stage"] {
            let r = score(&json!({"run": next(&s, &run, 9)["run"], "ok": true}));
            assert_eq!(r["end"], end);
            run = r["run"].clone();
        }
        assert_eq!(run["spare"], true);
        for end in ["retry", "over"] {
            let r = score(&json!({"run": next(&s, &run, 9)["run"], "ok": false}));
            assert_eq!((&r["end"], &r["streak"]), (&json!(end), &json!(5)));
            run = r["run"].clone();
        }
        assert_eq!((&run["streak"], &run["best"], &run["before"], &run["spare"]), (&json!(0), &json!(5), &json!(5), &json!(true)));
    }

    #[test]
    fn broken_or_missing_save_still_plays() {
        for run in [json!("hỏng"), json!({"best": 4}), json!({"id": "khong-co", "sentence": 9}), json!({"id": "v01", "sentence": 99})] {
            assert!(next(&learner(), &run, 1)["item"]["text"].is_string(), "{run}");
        }
        for level in ["", "A1", "C2"] {
            let s = State { level: level.into(), topics: vec!["khong-co".into()], ..Default::default() };
            assert!(next(&s, &Value::Null, 1)["item"].is_object());
        }
    }
}
