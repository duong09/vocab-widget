//! Lõi của app từ vựng. App và widget gọi cùng một hàm: gửi JSON vào, nhận JSON ra.
//! Trạng thái nằm trong `state.json` ở thư mục chung, có khóa file để app và widget không ghi đè nhau.

pub mod engine;
pub mod gop;
pub mod grade;
pub mod letters;
pub mod levels;
pub mod phrases;
pub mod text;

use engine::{Clock, Entry, Kind, Look, State, LAST_CLASS, NEEDED};
use phrases::Phrase;
use serde_json::{json, Value};
use std::ffi::{c_char, CStr, CString};
use std::fs;
use std::path::Path;

fn load(dir: &Path) -> State {
    let mut state: State =
        fs::read(dir.join("state.json")).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
    if state.seed == 0 {
        let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH);
        // Giữ trong 53 bit để JSON không làm tròn.
        state.seed = (now.map(|d| d.as_nanos() as u64).unwrap_or(1) | 1) & 0x1f_ffff_ffff_ffff;
    }
    state
}

fn save(dir: &Path, state: &State) -> std::io::Result<()> {
    let tmp = dir.join("state.tmp");
    fs::write(&tmp, serde_json::to_vec(state)?)?;
    fs::rename(tmp, dir.join("state.json"))
}

/// Viết hoa chữ đầu của phần giải thích.
pub(crate) fn cap(s: &str) -> String {
    let mut c = s.chars();
    c.next().map_or(String::new(), |f| f.to_uppercase().chain(c).collect())
}

fn card(p: &Phrase, s: &State, day: i64) -> Value {
    let g = s.prog(p.id);
    json!({
        "id": p.id, "topic": p.topic, "kind": p.kind_label(), "level": p.level,
        "text": p.text, "ipa": p.ipa, "vi": cap(p.vi), "en": cap(p.en),
        "example": p.example, "exampleVi": p.example_vi,
        "rank": g.class,
        "due": s.still_due(p.id, day), "daysLeft": if g.class > 0 && g.class < LAST_CLASS { g.due_day - day } else { -1 },
        "streak": if g.streak_day == day { g.streak } else { 0 },
        "passedToday": g.class > 0 && g.passed_day == day,
    })
}

/// Đáp án là định nghĩa tiếng Anh, hoặc là cụm tiếng Anh khi câu hỏi cho nghĩa Việt.
fn choices(list: &[&'static Phrase], reversed: bool) -> Value {
    list.iter().map(|p| json!({"id": p.id, "text": if reversed { p.text.to_string() } else { cap(p.en) }})).collect()
}

fn entry(e: &Entry, s: &State, day: i64) -> Value {
    let (four, two) = s.options(e.phrase.id, e.slot);
    let reversed = s.reversed(e.phrase.id, day);
    json!({
        "ask": if reversed { cap(e.phrase.vi) } else { e.phrase.text.to_string() },
        "tail": if reversed { "tiếng Anh là gì?" } else { "nghĩa là gì?" },
        "start": e.slot * s.span(),
        "home": s.home(), "lock": s.lock(),
        "kind": match e.kind { Kind::Full => "full", Kind::Ask => "ask", Kind::Result => "result" },
        "card": card(e.phrase, s, day),
        "four": choices(&four, reversed), "two": choices(&two, reversed),
        "correct": e.pin.as_ref().is_some_and(|p| p.correct),
        "count": e.pin.as_ref().map_or(0, |p| p.streak),
        "advanced": e.pin.as_ref().is_some_and(|p| p.advanced),
        "needed": NEEDED,
        "quizMode": s.quiz_mode,
    })
}

fn today(s: &State, clock: Clock) -> Value {
    let day = clock.day();
    let (goal, chosen) = s.goal_for(day);
    let cards = |ids: Vec<String>| -> Value {
        ids.iter().filter_map(|id| phrases::get(id)).map(|p| card(p, s, day)).collect()
    };
    let due: Vec<String> = s.progress.keys().filter(|id| s.still_due(id, day)).cloned().collect();
    let mut classes = [0u32; 6];
    for g in s.progress.values() {
        classes[g.class.min(LAST_CLASS) as usize] += 1;
    }
    let new = s.new_ids(day);
    let done = new.iter().filter(|id| s.prog(id).class > 0).count();
    json!({
        "home": s.home(), "lock": s.lock(), "minutes": s.pace(),
        "onboarded": s.onboarded, "level": s.level, "topics": s.topics, "quizMode": s.quiz_mode,
        "goal": goal, "goalChosen": chosen, "done": done,
        "new": cards(new), "due": cards(due),
        "classes": classes, "oldCount": s.plan_for(day).old.len(),
    })
}

fn question(s: &State, id: &str, form: &str, clock: Clock) -> Value {
    let Some(p) = phrases::get(id) else { return json!({"error": "không có cụm này"}) };
    let (four, _) = s.options(id, clock.now);
    let (title, prompt, by_phrase) = match form {
        "phrase" => ("Cụm nào có nghĩa này?", cap(p.vi), true),
        "fill" => ("Điền cụm còn thiếu", text::blank(p.example, p.text), true),
        _ => ("Nghĩa là gì?", p.text.to_string(), false),
    };
    let options: Value =
        four.iter().map(|o| json!({"id": o.id, "text": if by_phrase { o.text.to_string() } else { cap(o.en) }})).collect();
    json!({"title": title, "prompt": prompt, "options": options})
}

/// Trả về kết quả và cho biết có cần lưu trạng thái không.
fn run(s: &mut State, req: &Value, clock: Clock) -> (Value, bool) {
    let str_of = |k: &str| req[k].as_str().unwrap_or("");
    let id = str_of("id");
    let day = clock.day();
    let planned = s.plan.as_ref().is_some_and(|p| p.day == day);
    if s.onboarded {
        s.migrate(clock);
        s.ensure_plan(day);
    }
    let tidied = s.onboarded && s.tidy();
    let fresh_plan = s.onboarded && !planned || tidied;
    let mut changed = true;
    let out = match str_of("op") {
        "today" => {
            changed = fresh_plan;
            today(s, clock)
        }
        "timeline" => {
            changed = fresh_plan;
            // Đủ cho ít nhất 6 giờ, dù đổi nhanh hay chậm.
            let most = (6 * 3600 / s.span()).max(24);
            let entries: Value = s
                .timeline(clock, req["count"].as_i64().unwrap_or(1).min(most))
                .iter()
                .map(|e| entry(e, s, day))
                .collect();
            json!({"entries": entries, "quizMode": s.quiz_mode, "onboarded": s.onboarded})
        }
        "profile" => {
            let topics = req["topics"].as_array().into_iter().flatten();
            s.set_profile(str_of("level"), topics.filter_map(|t| t.as_str().map(String::from)).collect(), clock);
            today(s, clock)
        }
        "goal" => {
            s.set_goal(req["n"].as_u64().unwrap_or(10) as usize, clock);
            today(s, clock)
        }
        "mode" => {
            s.quiz_mode = req["quiz"].as_bool().unwrap_or(false);
            json!({"quizMode": s.quiz_mode})
        }
        "look" => {
            let look = |k: &str| serde_json::from_value::<Look>(req[k].clone()).ok();
            s.set_look(look("home"), look("lock"), req["minutes"].as_i64());
            today(s, clock)
        }
        "answer" => {
            match s.answer(id, str_of("choice"), clock, req["widget"].as_bool().unwrap_or(false)) {
                Some(p) => json!({
                    "correct": p.correct, "count": p.streak, "advanced": p.advanced, "class": s.prog(id).class
                }),
                None => json!({"error": "không có cụm này"}),
            }
        }
        "level_end" => {
            let n = |k: &str| req[k].as_u64().unwrap_or(0) as usize;
            json!({"passed": s.finish_level(n("n"), n("right"), n("total")), "need": levels::need(n("total"))})
        }
        "next" => {
            s.next(clock);
            json!({"ok": true})
        }
        "pass" => json!({"passed": s.pass(id, clock)}),
        "demo" => {
            s.demo(clock);
            today(s, clock)
        }
        "reset" => {
            *s = State { seed: s.seed, ..Default::default() };
            today(s, clock)
        }
        other => {
            changed = fresh_plan;
            match other {
                "library" => {
                    let list: Value = phrases::all().iter().map(|p| card(p, s, day)).collect();
                    json!({"cards": list})
                }
                "levels" => s.levels_json(),
                "quiz" => s.quiz_json(req["n"].as_u64().unwrap_or(1) as usize, req["salt"].as_u64().unwrap_or(0)),
                "lesson" => s.lesson_json(id, req["salt"].as_u64().unwrap_or(0)),
                "typed" => json!({"correct": phrases::get(id).is_some_and(|p| text::same_answer(str_of("text"), p.text))}),
                "question" => question(s, id, str_of("form"), clock),
                _ => json!({"error": format!("không có lệnh {other}")}),
            }
        }
    };
    (out, changed)
}

/// Chạy một lệnh: khóa, đọc, tính, lưu.
pub fn call(input: &str) -> Value {
    let req: Value = match serde_json::from_str(input) {
        Ok(v) => v,
        Err(e) => return json!({"error": e.to_string()}),
    };
    let dir = Path::new(req["dir"].as_str().unwrap_or("."));
    let clock = Clock { now: req["now"].as_i64().unwrap_or(0), tz: req["tz"].as_i64().unwrap_or(0) };
    let lock = fs::File::create(dir.join("state.lock"));
    if let Ok(f) = &lock {
        let _ = f.lock();
    }
    let mut state = load(dir);
    let (mut out, changed) = run(&mut state, &req, clock);
    if changed {
        if let Err(e) = save(dir, &state) {
            out["saveError"] = json!(e.to_string());
        }
    }
    if let Ok(f) = &lock {
        let _ = f.unlock();
    }
    out
}

/// # Safety
/// `input` phải là chuỗi C hợp lệ. Kết quả phải trả lại bằng `vocab_free`.
#[no_mangle]
pub unsafe extern "C" fn vocab_call(input: *const c_char) -> *mut c_char {
    let text = if input.is_null() { "".into() } else { unsafe { CStr::from_ptr(input) }.to_string_lossy() };
    let out = std::panic::catch_unwind(|| call(&text)).unwrap_or_else(|_| json!({"error": "lõi gặp lỗi"}));
    CString::new(out.to_string()).unwrap_or_default().into_raw()
}

/// # Safety
/// `sentence` khác 0 là chấm câu ví dụ. `id` là chuỗi C hợp lệ, `logits` có `frames * vocab` số và `hidden` có `frames * dim` số.
#[no_mangle]
pub unsafe extern "C" fn vocab_grade(
    id: *const c_char,
    sentence: i32,
    logits: *const f32,
    frames: isize,
    vocab: isize,
    hidden: *const f32,
    dim: isize,
) -> *mut c_char {
    let fail = || json!({"ok": false, "score": 0, "words": [], "problem": "Không chấm được bản ghi này. Bạn thử lại nhé."});
    let id = unsafe { CStr::from_ptr(id) }.to_string_lossy();
    let (frames, vocab, dim) = (frames.max(0) as usize, vocab.max(0) as usize, dim.max(0) as usize);
    let logits = unsafe { std::slice::from_raw_parts(logits, frames * vocab) };
    let hidden = unsafe { std::slice::from_raw_parts(hidden, frames * dim) };
    let out = std::panic::catch_unwind(|| phrases::get(&id).map(|p| grade::grade(p, sentence != 0, logits, vocab, hidden, dim)));
    let out = out.ok().flatten().unwrap_or_else(fail);
    CString::new(out.to_string()).unwrap_or_default().into_raw()
}

/// # Safety
/// `p` phải là kết quả của `vocab_call` và chỉ trả lại một lần.
#[no_mangle]
pub unsafe extern "C" fn vocab_free(p: *mut c_char) {
    if !p.is_null() {
        drop(unsafe { CString::from_raw(p) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp(name: &str) -> String {
        let d = std::env::temp_dir().join(format!("vocab_{name}_{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        d.to_string_lossy().into_owned()
    }

    fn req(dir: &str, now: i64, mut v: Value) -> Value {
        v["dir"] = json!(dir);
        v["now"] = json!(now);
        v["tz"] = json!(25_200);
        call(&v.to_string())
    }

    #[test]
    fn app_and_widget_share_one_state() {
        let d = temp("share");
        let now = 1_800_000_000;
        let t = req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep", "kid_bed"]}));
        assert_eq!(t["goal"], 10);
        assert_eq!(t["goalChosen"], false);
        req(&d, now, json!({"op": "goal", "n": 5}));
        req(&d, now, json!({"op": "demo"}));
        req(&d, now, json!({"op": "mode", "quiz": true}));
        let w = req(&d, now, json!({"op": "timeline", "count": 72}));
        assert_eq!(w["entries"].as_array().unwrap().len(), 72);
        let e = &w["entries"][0];
        assert_eq!(e["kind"], "ask");
        assert_eq!(e["start"].as_i64().unwrap() % 300, 0);
        let id = e["card"]["id"].as_str().unwrap();
        let r = req(&d, now, json!({"op": "answer", "id": id, "choice": id, "widget": true}));
        assert_eq!(r["count"], 1);
        let w = req(&d, now + 5, json!({"op": "timeline", "count": 2}));
        assert_eq!(w["entries"][0]["kind"], "result");
        assert_eq!(w["entries"][0]["count"], 1);
        assert_ne!(w["entries"][1]["kind"], "result");
        assert_eq!(req(&d, now, json!({"op": "today"}))["due"].as_array().unwrap().len(), 10);
    }

    #[test]
    fn widget_works_when_the_app_was_not_opened_today() {
        let d = temp("closed");
        let now = 1_800_000_000;
        req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let later = now + 5 * 86_400;
        let a = req(&d, later, json!({"op": "timeline", "count": 10}));
        let b = req(&d, later + 3000, json!({"op": "timeline", "count": 10}));
        let ids = |v: &Value| -> std::collections::BTreeSet<String> {
            v["entries"].as_array().unwrap().iter().map(|e| e["card"]["id"].to_string()).collect()
        };
        assert_eq!(ids(&a).len(), 10);
        assert_eq!(ids(&a), ids(&b));
    }

    #[test]
    fn bad_input_does_not_crash() {
        let d = temp("bad");
        assert!(call("không phải json")["error"].is_string());
        assert!(req(&d, 0, json!({"op": "lạ"}))["error"].is_string());
        assert!(req(&d, 0, json!({"op": "answer", "id": "zz"}))["error"].is_string());
        assert!(req(&d, 0, json!({"op": "question", "id": "zz"}))["error"].is_string());
        let c = CString::new("{}").unwrap();
        unsafe { vocab_free(vocab_call(c.as_ptr())) };
    }
}
