//! Lõi của app từ vựng. App và widget gọi cùng một hàm: gửi JSON vào, nhận JSON ra.
//! Trạng thái nằm trong `state.json` ở thư mục chung, có khóa file để app và widget không ghi đè nhau.

pub mod challenge;
pub mod deck;
pub mod drill;
pub mod engine;
pub mod exam;
pub mod gop;
pub mod grade;
pub mod guess;
pub mod letters;
pub mod levels;
pub mod melody;
pub mod path;
pub mod phrases;
pub mod pitch;
pub mod reading;
pub mod say;
pub mod speech;
pub mod sync;
pub mod talk;
pub mod text;
pub mod tips;
pub mod vocab;

use engine::{Clock, Entry, Kind, Look, State, LAST_CLASS, NEEDED};
use phrases::{Own, OwnSample, Phrase};
use serde_json::{json, Value};
use std::collections::BTreeSet;
use std::ffi::{c_char, CStr, CString};
use std::fs;
use std::path::Path;

const STATE: &str = "state.json";
/// Bản tốt của khoảng một ngày trước, dùng khi `state.json` hỏng.
const SPARE: &str = "state.bak.json";
const BROKEN: &str = "state.hong.json";
/// Tiến độ của người dùng máy trước khi chuyển sang tài khoản khác, giữ lại để còn cứu được.
const PREVIOUS: &str = "state.truoc.json";
const SPARE_AGE: std::time::Duration = std::time::Duration::from_secs(86_400);

/// Nil khi chưa có tệp hoặc tệp hỏng. Lỗi khi có tệp mà chưa đọc được, ví dụ lúc iPhone đang khóa.
fn read_state(path: &Path) -> std::io::Result<Option<State>> {
    match fs::read(path) {
        Ok(b) => Ok(serde_json::from_slice(&b).ok()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

fn nanos() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(1, |d| d.as_nanos() as u64)
}

/// Giữ trong 53 bit để JSON không làm tròn.
fn new_seed(nanos: u64) -> u64 {
    (nanos | 1) & 0x1f_ffff_ffff_ffff
}

fn load(dir: &Path) -> std::io::Result<State> {
    let main = dir.join(STATE);
    let mut state = match read_state(&main)? {
        Some(s) => s,
        None => {
            // Giữ lại tệp hỏng để còn cứu được, rồi dùng bản dự phòng.
            if main.exists() {
                fs::rename(&main, dir.join(BROKEN))?;
            }
            read_state(&dir.join(SPARE))?.unwrap_or_default()
        }
    };
    state.own.iter().for_each(phrases::register);
    let nanos = nanos();
    if state.seed == 0 {
        state.seed = new_seed(nanos);
    }
    if state.sync.device.is_empty() {
        state.sync.device = sync::new_device(state.seed, nanos);
    }
    Ok(state)
}

fn save(dir: &Path, state: &State) -> std::io::Result<()> {
    let (main, spare) = (dir.join(STATE), dir.join(SPARE));
    let fresh = fs::metadata(&spare).and_then(|m| m.modified()).is_ok_and(|t| t.elapsed().is_ok_and(|age| age < SPARE_AGE));
    if !fresh && main.exists() {
        // Không chép được bản dự phòng thì vẫn phải lưu tiến độ.
        let _ = fs::copy(&main, spare);
    }
    let tmp = dir.join("state.tmp");
    fs::write(&tmp, serde_json::to_vec(state)?)?;
    fs::rename(tmp, main)
}

/// Gộp bản của máy khác, hoặc khôi phục từ tệp sao lưu. `send` là bản đã gộp để gửi lên máy chủ.
fn merge(s: &mut State, req: &Value, clock: Clock) -> Value {
    let mut other = match sync::open(&req["remote"]) {
        Ok(o) => o,
        Err(e) => return e,
    };
    if req["op"] == "restore" {
        // Người học chủ động lấy lại, nên tiến độ trong tệp vẫn được nhận dù sau đó đã bấm xóa hết.
        other.sync.era = other.sync.era.max(s.sync.era);
        sync::revive(s, &mut other, clock.now);
    }
    let theirs = json!(other.shared());
    let before = json!(s.shared());
    s.merge(other);
    s.own.iter().for_each(phrases::register);
    let after = json!(s.shared());
    json!({"ok": true, "changed": after != before, "upload": after != theirs, "send": s.envelope(clock.now)})
}

/// Thay tiến độ trên máy bằng bản của tài khoản vừa đăng nhập, hoặc bằng trạng thái trống khi không có `remote`.
/// Khác `merge` ở chỗ không trộn tiến độ của hai người. Cách trình bày widget là của máy nên được giữ.
fn adopt(dir: &Path, s: &mut State, req: &Value) -> Value {
    let theirs = match &req["remote"] {
        Value::Null => None,
        v => match sync::open(v) {
            Ok(o) => Some(o),
            Err(e) => return e,
        },
    };
    let nanos = nanos();
    let seed = theirs.as_ref().map(|o| o.seed).filter(|n| *n > 0).unwrap_or_else(|| new_seed(nanos));
    let mut fresh = State {
        home_look: s.home_look.clone(),
        lock_look: s.lock_look.clone(),
        minutes: s.minutes,
        quiz_mode: s.quiz_mode,
        seed,
        ..Default::default()
    };
    // Mã máy mới, để nhật ký của người trước không bị tính cho người này.
    fresh.sync.device = sync::new_device(seed, nanos);
    if let Some(o) = theirs {
        fresh.merge(o);
        fresh.own.iter().for_each(phrases::register);
    }
    match switch(dir, &fresh) {
        Ok(()) => {
            *s = fresh;
            json!({"ok": true})
        }
        Err(e) => json!({"error": e.to_string()}),
    }
}

/// Bỏ bản dự phòng của người trước, vì lúc tệp hỏng nó sẽ hiện ra cho người sau. Không lưu được thì trả lại như cũ.
fn switch(dir: &Path, fresh: &State) -> std::io::Result<()> {
    let (main, previous) = (dir.join(STATE), dir.join(PREVIOUS));
    match fs::remove_file(dir.join(SPARE)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e),
        _ => {}
    }
    let had = main.exists();
    if had {
        fs::rename(&main, &previous)?;
    }
    if let Err(e) = save(dir, fresh) {
        if had {
            fs::rename(previous, main)?;
        }
        return Err(e);
    }
    Ok(())
}

/// Viết hoa chữ đầu của phần giải thích.
pub(crate) fn cap(s: &str) -> String {
    let mut c = s.chars();
    c.next().map_or(String::new(), |f| f.to_uppercase().chain(c).collect())
}

pub(crate) fn card(p: &Phrase, s: &State, day: i64) -> Value {
    let g = s.prog(p.id);
    let n = s.sample_no(p.id, day) % p.samples.len();
    let example = p.sample(n);
    json!({
        "id": p.id, "topic": p.topic, "kind": p.kind_label(), "level": p.level,
        "text": p.text, "ipa": p.ipa, "vi": cap(p.vi), "en": cap(p.en),
        "hint": s.own.iter().find(|o| o.id == p.id).map_or("", |o| o.hint.as_str()),
        "example": example.en, "exampleVi": example.vi, "exampleNo": n + 1, "exampleCount": p.samples.len(),
        "mute": p.ipa.is_empty(), "exampleMute": example.ipa.is_empty(),
        "rank": g.class,
        "due": s.still_due(p.id, day), "daysLeft": if g.class > 0 && g.class < LAST_CLASS { g.due_day - day } else { -1 },
        "streak": s.streak(p.id, day),
        "passedToday": g.class > 0 && g.passed_day == day,
        "saved": s.is_saved(p.id),
    })
}

/// Câu kế tiếp của lượt ôn, kèm hàng chờ để app gửi lại ở lần sau. Hàng trống là xong lượt.
fn review(s: &State, req: &Value, day: i64) -> Value {
    let list: Vec<&str> = req["queue"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
    let queue = s.review_queue(&list, req["last"].as_str().unwrap_or(""), day);
    let Some(p) = queue.first().and_then(|id| phrases::get(id)) else { return json!({"queue": []}) };
    let round = s.review_json(p.id, s.streak(p.id, day) as usize, req["salt"].as_u64().unwrap_or(0), day);
    json!({"queue": queue, "card": card(p, s, day), "round": round})
}

/// Danh sách mã cụm app gửi vào.
fn names(list: &Value) -> BTreeSet<&str> {
    list.as_array().into_iter().flatten().filter_map(Value::as_str).collect()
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

/// Một câu hỏi trong thông báo. Nút của thông báo hẹp nên đáp án là nghĩa Việt hoặc cụm, không phải định nghĩa tiếng Anh.
fn asking(s: &State, at: i64, day: i64, p: &'static Phrase) -> Value {
    let reversed = s.reversed(p.id, day);
    let (four, _) = s.options(p.id, at);
    let label = |p: &Phrase| if reversed { p.text.to_string() } else { cap(p.vi) };
    json!({
        "at": at, "id": p.id, "text": p.text, "vi": p.vi,
        "ask": if reversed { cap(p.vi) } else { p.text.to_string() },
        "tail": if reversed { "tiếng Anh là gì?" } else { "nghĩa là gì?" },
        "options": four.iter().map(|o| json!({"id": o.id, "text": label(o)})).collect::<Value>(),
    })
}

fn today(s: &State, clock: Clock) -> Value {
    let day = clock.day();
    let (goal, chosen) = s.goal_for(day);
    let cards = |ids: Vec<String>| -> Value {
        ids.iter().filter_map(|id| phrases::get(id)).map(|p| card(p, s, day)).collect()
    };
    let due: Vec<String> = s.progress.keys().filter(|id| s.still_due(id, day)).cloned().collect();
    let mut classes = [0u32; LAST_CLASS as usize + 1];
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
        "classes": classes, "oldCount": s.plan_for(day).old.len(), "weak": s.weak_count(), "vocab": s.vocab_json(),
        "path": s.path_json(day),
    })
}

/// Lưu một từ tự thêm. Phiên âm lấy từ từ điển trong app, chữ nào không có thì dùng cách đọc gửi kèm trong `sounds`.
/// `own_try` chỉ kiểm bản nháp AI viết: bỏ câu ví dụ hỏng, trả về phiên âm và các câu còn dùng được, không lưu gì.
fn own_save(s: &mut State, req: &Value, clock: Clock) -> Value {
    let trying = req["op"] == "own_try";
    let field = |v: &Value, k: &str| v[k].as_str().unwrap_or("").split_whitespace().collect::<Vec<_>>().join(" ");
    let fail = |m: String| json!({"error": m});
    let (id, text, vi, en) = (field(req, "id"), field(req, "text"), field(req, "vi"), field(req, "en"));
    let samples: Vec<OwnSample> = req["samples"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|v| OwnSample { en: field(v, "en"), vi: field(v, "vi"), ipa: String::new() })
        .filter(|x| !x.en.is_empty())
        .filter(|x| !trying || x.en.chars().count() <= 130 && x.vi.chars().count() <= 160 && text::find_phrase(&x.en, &text).is_some())
        .collect();
    for (name, value, most) in [("Từ hoặc cụm", &text, 40), ("Nghĩa tiếng Việt", &vi, 50), ("Nghĩa tiếng Anh", &en, 90)] {
        if value.is_empty() {
            return fail(format!("{name} đang để trống."));
        }
        if value.chars().count() > most {
            return fail(format!("{name} dài quá {most} chữ cái, widget không hiện hết. Bạn rút gọn nhé."));
        }
    }
    if text::tokens(&text).is_empty() || samples.is_empty() {
        return fail("Cần ít nhất một câu ví dụ tiếng Anh.".into());
    }
    if let Some(x) = samples.iter().find(|x| x.en.chars().count() > 130 || x.vi.chars().count() > 160) {
        return fail(format!("Câu “{}” quá dài. Bạn rút gọn nhé.", x.en));
    }
    if let Some(x) = samples.iter().find(|x| text::find_phrase(&x.en, &text).is_none()) {
        return fail(format!("Câu “{}” chưa có “{text}”.", x.en));
    }
    if let Some(same) = own_find(s, &text).filter(|p| p.id != id) {
        return json!({"error": "Cụm này đã có trong kho.", "id": same.id});
    }
    let dict = req["dict"].as_str().and_then(|p| fs::read_to_string(p).ok()).unwrap_or_default();
    let extra: Vec<(String, String)> =
        req["sounds"].as_array().into_iter().flatten().map(|v| (field(v, "word"), field(v, "phones"))).collect();
    let texts: Vec<&str> = samples.iter().map(|x| x.en.as_str()).chain([text.as_str()]).collect();
    let sounds = say::Sounds::new(&dict, &extra, &texts);
    let samples: Vec<OwnSample> = samples.iter().map(|x| OwnSample { ipa: sounds.ipa(&x.en), ..x.clone() }).collect();
    let ipa = Some(sounds.ipa(&text)).filter(|i| !i.is_empty()).map_or(String::new(), |i| format!("/{i}/"));
    // Sửa mà đổi chữ thì từ điển được tra lại, còn chữ lạ giữ cách đọc đã có.
    let old = s.own.iter().find(|o| o.id == id).cloned();
    let ipa = match &old {
        Some(o) if ipa.is_empty() && o.text == text => o.ipa.clone(),
        _ => ipa,
    };
    // Lời giải thích không bắt buộc, dài quá thì bỏ chứ không chặn việc lưu.
    let hint = Some(field(req, "hint")).filter(|h| h.chars().count() <= 220).unwrap_or_default();
    if trying {
        let kept: Value = samples.iter().map(|x: &OwnSample| json!({"en": x.en, "vi": x.vi})).collect();
        return json!({"ipa": ipa, "samples": kept});
    }
    let id = old.map_or_else(|| (0..).map(|n| format!("u{}-{}{n}", clock.now, s.sync.device)).find(|i| phrases::get(i).is_none()).unwrap_or_default(), |o| o.id);
    let kind = Some(field(req, "kind")).filter(|k| ["p", "i", "s", "n", "v", "a", "d"].contains(&k.as_str())).unwrap_or("c".into());
    s.save_own(Own { id: id.clone(), kind, level: s.level.clone(), text, vi, en, ipa, hint, samples }, clock);
    json!({"id": id})
}

/// Mã âm cho giọng đọc trong app. Ưu tiên phiên âm gửi kèm, rồi phiên âm đã lưu, rồi tới từ điển.
/// Vẫn thiếu thì đoán theo mặt chữ và báo `guessed`, để app không giữ cách đọc đoán khi đã có phiên âm đúng.
fn speak(s: &State, req: &Value) -> Value {
    let text = req["text"].as_str().unwrap_or("").trim();
    let given = req["ipa"].as_str().unwrap_or("");
    let own: Vec<&Phrase> = s.own.iter().filter_map(|o| phrases::get(&o.id)).collect();
    let all = || phrases::all().iter().chain(own.iter().copied());
    let lines = || all().flat_map(|p| std::iter::once((p.text, p.ipa)).chain(p.samples.iter().map(|x| (x.en, x.ipa))));
    let saved = lines().find(|(en, _)| *en == text).map_or("", |(_, ipa)| ipa);
    if let Some(parts) = [given, saved].iter().map(|ipa| speech::parts(ipa, text)).find(|p| !p.is_empty()) {
        return json!({"parts": parts, "guessed": false});
    }
    let dict = req["dict"].as_str().and_then(|p| fs::read_to_string(p).ok()).unwrap_or_default();
    let field = |v: &Value, k: &str| v[k].as_str().unwrap_or("").to_string();
    let extra: Vec<(String, String)> =
        req["sounds"].as_array().into_iter().flatten().map(|v| (field(v, "word"), field(v, "phones"))).collect();
    let parts = speech::parts(&say::Sounds::new(&dict, &extra, &[text]).ipa(text), text);
    if !parts.is_empty() {
        return json!({"parts": parts, "guessed": false});
    }
    let known = |word: &str| lines().find_map(|(en, ipa)| say::word_in(en, ipa, word));
    let (ipa, spoken) = guess::read(&dict, &extra, known, text);
    json!({"parts": speech::parts(&ipa, &spoken), "guessed": true})
}

/// Cụm đã có trong kho hoặc trong danh sách tự thêm.
fn own_find(s: &State, text: &str) -> Option<&'static Phrase> {
    let own = s.own.iter().filter_map(|o| phrases::get(&o.id));
    phrases::all().iter().chain(own).find(|p| text::same_answer(text, p.text))
}

fn reading_json(s: &State, paragraphs: &Value, ids: &Value, day: i64) -> Value {
    let ids: Vec<String> = ids.as_array().into_iter().flatten().filter_map(|x| x.as_str().map(String::from)).collect();
    let cards: Value = ids.iter().filter_map(|id| phrases::get(id)).map(|p| card(p, s, day)).collect();
    json!({"layout": reading::layout(paragraphs, &ids), "cards": cards})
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
    let lengthened = s.lengthen();
    let fresh_plan = s.onboarded && !planned || tidied || lengthened;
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
        "ask_times" => {
            changed = fresh_plan;
            let times: Vec<i64> = req["times"].as_array().into_iter().flatten().filter_map(|t| t.as_i64()).collect();
            let asked = if s.onboarded && s.quiz_mode { s.quiz(&times, str_of("last"), clock.tz) } else { vec![] };
            json!({"questions": asked.iter().map(|(at, day, p)| asking(s, *at, *day, p)).collect::<Value>()})
        }
        "profile" => {
            let topics = req["topics"].as_array().into_iter().flatten();
            s.set_profile(str_of("level"), topics.filter_map(|t| t.as_str().map(String::from)).collect(), clock);
            today(s, clock)
        }
        "path" => {
            let n = |k: &str| req[k].as_i64().unwrap_or(0);
            if !s.set_path(str_of("purpose"), n("minutes"), n("examIn"), str_of("level"), clock) {
                return (json!({"error": "không có mục đích này"}), false);
            }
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
        "keep" => json!({"ok": s.keep(id, req["on"].as_bool().unwrap_or(true), clock)}),
        "remember" => json!({"ok": s.remember(id, req["known"].as_bool().unwrap_or(false), clock)}),
        "own_save" => own_save(s, req, clock),
        "speak" => {
            changed = fresh_plan;
            speak(s, req)
        }
        "own_try" => {
            changed = fresh_plan;
            own_save(s, req, clock)
        }
        "own_remove" => json!({"ok": s.remove_own(id)}),
        "promote" => json!({"ok": s.promote(id, clock)}),
        "reading" => {
            let v = s.choose_reading(clock, req["next"].as_bool().unwrap_or(false));
            let mut out = reading_json(s, &v["paragraphs"], &v["ids"], day);
            out["reading"] = v.clone();
            out["done"] = json!(s.reads.get(v["id"].as_str().unwrap_or("")) == Some(&day));
            out
        }
        "reading_done" => {
            s.reads.insert(id.to_string(), day);
            json!({"ok": true})
        }
        "exam_draft" => {
            s.save_draft(id, &req["draft"]);
            json!({"ok": true})
        }
        "exam_submit" => s.submit_exam(id, req, day),
        "vocab_score" => {
            let answers = req["answers"].as_object().into_iter().flatten().filter_map(|(w, a)| Some((w.as_str(), a.as_str()?))).collect();
            s.score_words(&answers, day)
        }
        "backup" => {
            changed = fresh_plan;
            json!({"backup": s.envelope(clock.now)})
        }
        "merge" | "restore" => merge(s, req, clock),
        "demo" => {
            s.demo(clock);
            today(s, clock)
        }
        "reset" => {
            // Từ tự thêm là của người học viết ra, nên xóa tiến độ thì vẫn giữ.
            *s = State { seed: s.seed, own: std::mem::take(&mut s.own), saved: std::mem::take(&mut s.saved), lengthened: true, ..Default::default() };
            today(s, clock)
        }
        other => {
            changed = fresh_plan;
            match other {
                "library" => {
                    let own = s.own.iter().rev().filter_map(|o| phrases::get(&o.id));
                    let list: Value = own.chain(phrases::all()).map(|p| card(p, s, day)).collect();
                    json!({"cards": list})
                }
                "own_find" => json!({"card": own_find(s, str_of("text")).map(|p| card(p, s, day))}),
                "own" => match s.own.iter().find(|o| o.id == id) {
                    Some(o) => json!({"id": o.id, "text": o.text, "vi": o.vi, "en": o.en, "hint": o.hint, "kind": o.kind, "samples": o.samples}),
                    None => json!({"error": "không có từ này"}),
                },
                "layout" => reading_json(s, &req["paragraphs"], &req["ids"], day),
                "vocab_words" => {
                    let list = vocab::questions(s.seed, req["salt"].as_u64().unwrap_or(0));
                    json!({"words": list.iter().map(|q| json!({"text": q.word, "answer": q.answer, "options": q.options})).collect::<Vec<_>>()})
                }
                "challenge" => s.challenge(req),
                "challenge_score" => challenge::score(req),
                "talks" => talk::list(),
                "talk_try" => talk::check(req),
                "exams" => s.exams_json(),
                "exam" => s.exam_json(id),
                "exam_result" => s.exam_result(id),
                "levels" => s.levels_json(),
                "said" => {
                    let n = req["sentence"].as_u64().unwrap_or(0) as usize;
                    phrases::get(id).map_or(json!({"error": "không có cụm này"}), |p| match n {
                        0 => json!({"text": p.text, "ipa": p.ipa}),
                        n => json!({"text": p.sample(n - 1).en, "ipa": p.sample(n - 1).ipa}),
                    })
                }
                "quiz" => s.quiz_json(req["n"].as_u64().unwrap_or(1) as usize, req["salt"].as_u64().unwrap_or(0)),
                "decks" => s.decks_json(&names(&req["drawn"]), day),
                "flash" => {
                    let drawn = req["drawn"].is_array().then(|| names(&req["drawn"]));
                    s.flash_json(str_of("deck"), drawn.as_ref(), req["salt"].as_u64().unwrap_or(0), day)
                }
                "drill" => {
                    let ids: Vec<&str> = req["ids"].as_array().into_iter().flatten().filter_map(|v| v.as_str()).collect();
                    s.drill_json(&ids, req["salt"].as_u64().unwrap_or(0), day)
                }
                "review" => review(s, req, day),
                "typed" => phrases::get(id).map_or(json!({"correct": false, "near": false}), |p| drill::typed(p, str_of("text"), str_of("full"))),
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
    let mut state = match load(dir) {
        Ok(s) => s,
        // Chưa đọc được thì dừng, vì lưu tiếp sẽ ghi đè tiến độ bằng trạng thái trống.
        Err(e) => return json!({"error": e.to_string()}),
    };
    let before = state.clone();
    let (mut out, changed) = match req["op"].as_str() {
        Some("adopt") => (adopt(dir, &mut state, &req), false),
        _ => run(&mut state, &req, clock),
    };
    if changed {
        if !matches!(req["op"].as_str(), Some("merge" | "restore")) {
            sync::stamp(&before, &mut state, req["op"] == "reset", clock.now);
        }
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

fn graded(result: std::thread::Result<Option<Value>>) -> *mut c_char {
    let fail = || json!({"ok": false, "score": 0, "words": [], "problem": "Không chấm được bản ghi này. Bạn thử lại nhé."});
    let out = result.ok().flatten().unwrap_or_else(fail);
    CString::new(out.to_string()).unwrap_or_default().into_raw()
}

/// # Safety
/// `data` có ít nhất `rows * columns` số.
unsafe fn table<'a>(data: *const f32, rows: isize, columns: isize) -> (&'a [f32], usize) {
    let (rows, columns) = (rows.max(0) as usize, columns.max(0) as usize);
    (unsafe { std::slice::from_raw_parts(data, rows * columns) }, columns)
}

/// Số đo giọng mẫu do `vocab_melody` trả về. NULL hoặc chuỗi lạ thì coi như không có.
///
/// # Safety
/// `p` là NULL hoặc chuỗi C hợp lệ.
unsafe fn melody_of(p: *const c_char) -> Option<melody::Melody> {
    (!p.is_null()).then(|| unsafe { CStr::from_ptr(p) }.to_string_lossy()).and_then(|s| serde_json::from_str(&s).ok())
}

/// Chấm một cụm hoặc câu có sẵn phiên âm. Cụm trong kho thì lấy chữ và phiên âm từ lệnh `said`, câu luyện nói thì từ `talk_try`.
///
/// # Safety
/// `text` và `ipa` là chuỗi C hợp lệ, `logits` có `frames * vocab` số và `hidden` có `frames * dim` số.
/// `audio` có `count` số, là bản ghi 16 kHz đã đưa vào model. `sample` là NULL hoặc kết quả của `vocab_melody`.
#[no_mangle]
pub unsafe extern "C" fn vocab_grade_text(
    text: *const c_char,
    ipa: *const c_char,
    logits: *const f32,
    frames: isize,
    vocab: isize,
    hidden: *const f32,
    dim: isize,
    audio: *const f32,
    count: isize,
    sample: *const c_char,
) -> *mut c_char {
    let (text, ipa) = unsafe { (CStr::from_ptr(text).to_string_lossy(), CStr::from_ptr(ipa).to_string_lossy()) };
    let ((logits, vocab), (hidden, dim)) = unsafe { (table(logits, frames, vocab), table(hidden, frames, dim)) };
    let sample = unsafe { melody_of(sample) };
    let voice = grade::Voice { audio: unsafe { table(audio, count, 1) }.0, sample: sample.as_ref() };
    graded(std::panic::catch_unwind(|| Some(grade::grade_text(&text, &ipa, logits, vocab, hidden, dim, &voice))))
}

/// Đo cách nhấn nhá của giọng mẫu. Kết quả là JSON để đưa lại vào `sample` khi chấm người học, hoặc "null" khi không đo được.
///
/// # Safety
/// `text` và `ipa` là chuỗi C hợp lệ, `logits` có `frames * vocab` số và `audio` có `count` số.
#[no_mangle]
pub unsafe extern "C" fn vocab_melody(
    text: *const c_char,
    ipa: *const c_char,
    logits: *const f32,
    frames: isize,
    vocab: isize,
    audio: *const f32,
    count: isize,
) -> *mut c_char {
    let (text, ipa) = unsafe { (CStr::from_ptr(text).to_string_lossy(), CStr::from_ptr(ipa).to_string_lossy()) };
    let ((logits, vocab), (audio, _)) = unsafe { (table(logits, frames, vocab), table(audio, count, 1)) };
    let found = std::panic::catch_unwind(|| grade::melody(&text, &ipa, logits, vocab, audio)).ok().flatten();
    CString::new(json!(found).to_string()).unwrap_or_default().into_raw()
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
    fn challenge_goes_through_call_without_touching_progress() {
        let d = temp("thu_thach");
        let now = 1_800_000_000;
        let before = req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let open = req(&d, now, json!({"op": "challenge", "run": {}, "salt": 5}));
        assert_eq!(open["item"]["id"], open["run"]["id"]);
        let scored = req(&d, now, json!({"op": "challenge_score", "run": open["run"], "ok": true}));
        assert_eq!((&scored["end"], &scored["run"]["streak"]), (&json!("passed"), &json!(1)));
        assert_eq!(req(&d, now, json!({"op": "today"})), before);
    }

    #[test]
    fn the_word_test_goes_through_call_and_keeps_the_old_result_when_guessing() {
        let d = temp("do_von_tu");
        let now = 1_800_000_000;
        let words = req(&d, now, json!({"op": "vocab_words", "salt": 5}))["words"].as_array().unwrap().clone();
        let score = |pick: &dyn Fn(&Value) -> Value| {
            let answers: serde_json::Map<String, Value> = words.iter().map(|w| (w["text"].as_str().unwrap().into(), pick(w))).collect();
            req(&d, now, json!({"op": "vocab_score", "answers": answers}))
        };
        let good = score(&|w| w["answer"].clone());
        assert!(good["ok"] == true && good["missed"] == json!([]) && good["vocab"]["high"] == 10000, "{good}");
        let wrong = score(&|w| w["options"].as_array().unwrap().iter().find(|o| **o != w["answer"]).unwrap().clone());
        assert!(wrong["ok"] == false && wrong["missed"].as_array().unwrap().len() == words.len());
        assert_eq!(req(&d, now, json!({"op": "today"}))["vocab"], good["vocab"]);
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
    fn level_quiz_still_has_its_questions() {
        let d = temp("level_quiz");
        let q = req(&d, 1_800_000_000, json!({"op": "quiz", "n": 1, "salt": 5}));
        assert_eq!(q["questions"].as_array().unwrap().len(), 10);
        assert_eq!(q["need"], 8);
    }

    #[test]
    fn notification_questions_rotate_and_drop_finished_phrases() {
        let d = temp("quiz");
        let now = 1_800_000_000;
        let ask = |last: &str| {
            let times: Vec<i64> = (0..30).map(|i| now + i * 60).collect();
            req(&d, now, json!({"op": "ask_times", "times": times, "last": last}))["questions"].as_array().unwrap().clone()
        };
        req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        // Chế độ Hiện đủ thì không hỏi.
        assert!(ask("").is_empty());
        req(&d, now, json!({"op": "mode", "quiz": true}));
        let list = ask("");
        assert_eq!(list.len(), 30);
        for pair in list.windows(2) {
            assert_ne!(pair[0]["id"], pair[1]["id"]);
        }
        for q in &list {
            let options = q["options"].as_array().unwrap();
            assert_eq!(options.len(), 4);
            assert_eq!(options.iter().filter(|o| o["id"] == q["id"]).count(), 1);
        }
        let first = list[0]["id"].as_str().unwrap();
        assert_eq!(ask(first)[0]["id"], list[1]["id"]);
        for n in 1..=3 {
            assert_eq!(req(&d, now, json!({"op": "answer", "id": first, "choice": first}))["count"], n);
        }
        assert!(ask("").iter().all(|q| q["id"] != first));
        // Trả lời từ thông báo không ghim kết quả lên widget.
        assert_ne!(req(&d, now, json!({"op": "timeline", "count": 1}))["entries"][0]["kind"], "result");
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
    fn a_word_can_be_added_edited_and_removed() {
        let d = temp("own");
        let now = 1_800_000_000;
        req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let dict = Path::new(&d).join("dict.txt");
        fs::write(&dict, "go G OW1\nwe W IY1\nwent W EH1 N T\n").unwrap();
        let word = |en: &str| json!({
            "op": "own_save", "text": "go stargazing", "vi": "đi ngắm sao", "en": "to go out and look at the stars", "kind": "c", "hint": "Nói khi ra ngoài ban đêm chỉ để ngắm sao.",
            "samples": [{"en": en, "vi": "Chúng tôi đi ngắm sao."}], "dict": dict.to_string_lossy(),
            "sounds": [{"word": "stargazing", "phones": "S T AA1 R G EY2 Z IH0 NG"}],
        });
        assert!(req(&d, now, word("We looked at the sky."))["error"].is_string());
        let mut draft = word("We went stargazing.");
        draft["op"] = json!("own_try");
        draft["samples"].as_array_mut().unwrap().push(json!({"en": "We looked at the sky.", "vi": "x"}));
        let r = req(&d, now, draft);
        assert_eq!((r["samples"].as_array().unwrap().len(), &r["ipa"]), (1, &json!("/ɡoʊ ˈstɑrˌɡeɪzɪŋ/")));
        assert!(req(&d, now, json!({"op": "own_find", "text": "go stargazing"}))["card"].is_null(), "chỉ kiểm thì không lưu");
        let id = req(&d, now, word("We went stargazing."))["id"].as_str().unwrap().to_string();
        assert!(req(&d, now, word("We went stargazing."))["error"].is_string(), "không thêm trùng");
        let t = req(&d, now, json!({"op": "today"}));
        assert_eq!(t["new"][0]["id"], id.as_str());
        assert_eq!(t["new"][0]["hint"], "Nói khi ra ngoài ban đêm chỉ để ngắm sao.");
        assert_eq!(t["new"][0]["ipa"], "/ɡoʊ ˈstɑrˌɡeɪzɪŋ/");
        assert_eq!((&t["new"][0]["mute"], &t["new"][0]["exampleMute"], &t["new"][0]["topic"]), (&json!(false), &json!(false), &json!(phrases::OWN)));
        let mut v = word("We went stargazing together.");
        v["id"] = json!(id);
        v["sounds"] = json!([]);
        assert_eq!(req(&d, now, v)["id"], id.as_str());
        let c = req(&d, now, json!({"op": "own_find", "text": "Go stargazing"}));
        assert_eq!(c["card"]["example"], "We went stargazing together.");
        assert_eq!((&c["card"]["mute"], &c["card"]["exampleMute"]), (&json!(false), &json!(true)));
        let q = req(&d, now, json!({"op": "drill", "ids": [id]}));
        assert_eq!(q["rounds"][1]["line"], "We ____ together.");
        assert_eq!(req(&d, now, json!({"op": "own", "id": id}))["samples"].as_array().unwrap().len(), 1);
        req(&d, now, json!({"op": "reset"}));
        assert!(req(&d, now, json!({"op": "own_find", "text": "go stargazing"}))["card"].is_object());
        req(&d, now, json!({"op": "own_remove", "id": id}));
        assert!(req(&d, now, json!({"op": "own_find", "text": "go stargazing"}))["card"].is_null());
        assert_eq!(req(&d, now, json!({"op": "own_find", "text": "put off"}))["card"]["id"], "v02");
        let said = |text: &str| req(&d, now, json!({"op": "speak", "text": text, "dict": dict.to_string_lossy()})).clone();
        let first = |v: &Value| v["parts"][0].as_array().map_or(0, Vec::len);
        for text in ["put off", "We go."] {
            assert!(first(&said(text)) > 4 && said(text)["guessed"] == false, "{text}");
        }
        for text in ["We zorb.", "It costs $5 at 7:30 p.m.", "Hoa's chatbots"] {
            assert!(first(&said(text)) > 4 && said(text)["guessed"] == true, "{text}");
        }
        assert_eq!(said("…")["parts"], json!([]));
    }

    #[test]
    fn flashcards_and_group_lessons_work_through_commands() {
        let d = temp("flash");
        let now = 1_800_000_000;
        let ask = |v: Value| req(&d, now, v);
        ask(json!({"op": "profile", "level": "B1", "topics": []}));
        let before = ask(json!({"op": "today"}));
        assert_eq!(ask(json!({"op": "keep", "id": "v02", "on": true}))["ok"], true);
        assert_eq!(ask(json!({"op": "remember", "id": "v10", "known": false}))["ok"], true);
        let decks = ask(json!({"op": "decks"}));
        let counts: Vec<i64> = decks["decks"].as_array().unwrap().iter().map(|x| x["count"].as_i64().unwrap()).collect();
        assert_eq!(counts, [10, 0, 1, 1]);
        let quiz = ask(json!({"op": "flash", "deck": "saved", "salt": 3, "drawn": ["v10", "v23"]}));
        let drawn: Vec<&str> = quiz["cards"].as_array().unwrap().iter().map(|c| c["card"]["id"].as_str().unwrap()).collect();
        assert_eq!(drawn, ["v10", "v23"], "đố hình bỏ cụm không có tranh");
        assert_eq!(ask(json!({"op": "decks", "drawn": ["v02"]}))["decks"][3], json!({"id": "saved", "count": 1, "drawn": 1, "quiz": 1}));
        let cards = ask(json!({"op": "flash", "deck": "saved", "salt": 3}));
        assert_eq!((&cards["cards"][0]["card"]["id"], &cards["cards"][0]["card"]["saved"]), (&json!("v02"), &json!(true)));
        assert_eq!(cards["cards"][0]["round"]["item"]["options"].as_array().unwrap().len(), 4);
        assert_eq!(ask(json!({"op": "drill", "ids": ["v02", "v10", "v23"]}))["rounds"].as_array().unwrap().len(), 12);
        let typed = ask(json!({"op": "typed", "id": "v02", "text": "put of", "full": ""}));
        assert_eq!((&typed["correct"], &typed["near"]), (&json!(false), &json!(true)));
        let after = ask(json!({"op": "today"}));
        assert_eq!((&after["weak"], &after["new"], &after["due"]), (&json!(1), &before["new"], &before["due"]));
        ask(json!({"op": "reset"}));
        assert_eq!(ask(json!({"op": "decks"}))["decks"][3]["count"], 1, "xóa tiến độ vẫn giữ bộ thẻ tự lưu");
        assert_eq!(ask(json!({"op": "today"}))["weak"], 0);
    }

    #[test]
    fn a_review_runs_through_commands() {
        let d = temp("review");
        let now = 1_800_000_000;
        let ask = |v: Value| req(&d, now, v);
        ask(json!({"op": "profile", "level": "B1", "topics": []}));
        assert_eq!(ask(json!({"op": "review"})), json!({"queue": []}), "chưa có cụm đến hạn");
        ask(json!({"op": "demo"}));
        let first = ask(json!({"op": "review"}));
        let id = first["queue"][0].clone();
        assert_eq!(first["queue"].as_array().unwrap().len(), 5);
        assert_eq!((&first["card"]["id"], &first["round"]["id"], &first["round"]["step"]), (&id, &id, &json!("recall")));
        ask(json!({"op": "answer", "id": id, "choice": id}));
        let second = ask(json!({"op": "review", "queue": first["queue"], "last": id}));
        assert_eq!((&second["queue"][0], &second["queue"][4]), (&first["queue"][1], &id));
    }

    #[test]
    fn a_saved_phrase_tells_what_to_read_aloud() {
        let d = temp("said");
        let p = phrases::get("v02").unwrap();
        let said = |n: usize| req(&d, 0, json!({"op": "said", "id": "v02", "sentence": n}));
        assert_eq!(said(0), json!({"text": p.text, "ipa": p.ipa}));
        assert_eq!(said(1), json!({"text": p.sample(0).en, "ipa": p.sample(0).ipa}));
        assert!(req(&d, 0, json!({"op": "said", "id": "zz"}))["error"].is_string());
    }

    /// Đi đúng đường app gọi: đo giọng mẫu, rồi chấm người học kèm số đo đó.
    #[test]
    fn melody_and_grade_work_through_c() {
        let (text, ipa) = (CString::new("put off").unwrap(), CString::new("ˈpʊt ˈɔf").unwrap());
        let (logits, hidden, audio) = (vec![0.0f32; 392 * 20], vec![0.0f32; 1024 * 20], vec![0.0f32; 6400]);
        let take = |p: *mut c_char| {
            let v: Value = serde_json::from_str(&unsafe { CStr::from_ptr(p) }.to_string_lossy()).unwrap();
            unsafe { vocab_free(p) };
            v
        };
        let grade = |sample: *const c_char| {
            take(unsafe {
                vocab_grade_text(text.as_ptr(), ipa.as_ptr(), logits.as_ptr(), 20, 392, hidden.as_ptr(), 1024, audio.as_ptr(), 6400, sample)
            })
        };
        let quiet = take(unsafe { vocab_melody(text.as_ptr(), ipa.as_ptr(), logits.as_ptr(), 20, 392, audio.as_ptr(), 6400) });
        assert!(quiet.is_null());
        assert!(grade(std::ptr::null())["score"].is_number() && grade(ipa.as_ptr())["melody"].is_null());
    }

    #[test]
    fn reading_of_the_day_marks_its_phrases() {
        let d = temp("reading");
        let now = 1_800_000_000;
        req(&d, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let r = req(&d, now, json!({"op": "reading"}));
        assert!(!r["cards"].as_array().unwrap().is_empty() && r["done"] == false);
        req(&d, now, json!({"op": "reading_done", "id": r["reading"]["id"]}));
        assert_eq!(req(&d, now, json!({"op": "reading"}))["done"], true);
        let l = req(&d, now, json!({"op": "layout", "paragraphs": ["We had to put the meeting off, sadly."], "ids": ["v02"]}));
        let ids: Vec<&str> = l["layout"][0].as_array().unwrap().iter().map(|w| w["id"].as_str().unwrap()).collect();
        assert_eq!(ids, ["", "", "", "v02", "v02", "v02", "v02", ""]);
    }

    #[test]
    fn a_path_sets_the_day_and_travels_to_another_phone() {
        let (a, b) = (temp("path_a"), temp("path_b"));
        let now = 1_800_000_000;
        let t = req(&a, now, json!({"op": "path", "purpose": "ielts", "minutes": 15, "examIn": 400, "level": "B1"}));
        assert_eq!((&t["onboarded"], &t["goal"], &t["goalChosen"]), (&json!(true), &json!(8), &json!(true)));
        assert_eq!((&t["path"]["purpose"], &t["path"]["examIn"], &t["path"]["planned"]), (&json!("ielts"), &json!(400), &json!(8)));
        assert!(req(&a, now, json!({"op": "path", "purpose": "lạ"}))["error"].is_string());
        let t = req(&a, now + 1, json!({"op": "goal", "n": 5}));
        assert_eq!((&t["path"]["daily"], &t["path"]["planned"]), (&json!(5), &json!(8)), "đổi tay chỉ cho hôm nay");
        assert_eq!(req(&a, now + 86_400, json!({"op": "today"}))["goal"], 8);
        let file = req(&a, now + 86_401, json!({"op": "backup"}))["backup"].clone();
        req(&b, now + 86_402, json!({"op": "merge", "remote": file}));
        assert_eq!(req(&b, now + 86_403, json!({"op": "today"}))["path"]["examIn"], 399);
    }

    #[test]
    fn a_broken_file_falls_back_to_the_spare() {
        let d = temp("broken");
        let now = 1_800_000_000;
        req(&d, now, json!({"op": "profile", "level": "C1", "topics": ["vstep"]}));
        req(&d, now, json!({"op": "goal", "n": 5}));
        assert!(Path::new(&d).join(SPARE).exists());
        fs::write(Path::new(&d).join(STATE), "{\"level\": ").unwrap();
        let t = req(&d, now, json!({"op": "today"}));
        assert_eq!((&t["level"], &t["onboarded"]), (&json!("C1"), &json!(true)));
        assert!(Path::new(&d).join(BROKEN).exists());
    }

    #[test]
    fn an_unreadable_file_is_never_overwritten() {
        let d = temp("locked");
        // Một thư mục cùng tên cũng không đọc được, giống tệp đang bị iPhone khóa.
        fs::create_dir(Path::new(&d).join(STATE)).unwrap();
        assert!(req(&d, 1_800_000_000, json!({"op": "goal", "n": 5}))["error"].is_string());
        assert!(!Path::new(&d).join("state.tmp").exists());
    }

    #[test]
    fn two_phones_share_progress_and_a_backup_undoes_a_reset() {
        let (a, b) = (temp("phone_a"), temp("phone_b"));
        let now = 1_800_000_000;
        req(&a, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let id = req(&a, now, json!({"op": "today"}))["new"][0]["id"].clone();
        req(&a, now + 1, json!({"op": "pass", "id": id}));
        let file = req(&a, now + 2, json!({"op": "backup"}))["backup"].clone();

        let r = req(&b, now + 3, json!({"op": "merge", "remote": file}));
        assert_eq!((&r["ok"], &r["changed"], &r["upload"]), (&json!(true), &json!(true), &json!(false)));
        assert_eq!(req(&b, now + 4, json!({"op": "today"}))["done"], 1);
        let r = req(&a, now + 5, json!({"op": "merge", "remote": r["send"]}));
        assert_eq!((&r["changed"], &r["upload"]), (&json!(false), &json!(false)), "hai máy đã giống nhau");

        req(&a, now + 6, json!({"op": "reset"}));
        assert_eq!(req(&a, now + 7, json!({"op": "today"}))["onboarded"], false);
        req(&a, now + 8, json!({"op": "restore", "remote": file}));
        assert_eq!(req(&a, now + 9, json!({"op": "library"}))["cards"].as_array().unwrap().iter().find(|c| c["id"] == id).unwrap()["rank"], 1);
        assert!(req(&a, now, json!({"op": "restore", "remote": {}}))["error"].is_string());
    }

    /// Đổi mã app thì iOS coi là app mới, nên tệp sao lưu là đường duy nhất mang tiến độ sang.
    #[test]
    fn a_backup_carries_everything_into_a_new_install() {
        let (old, new) = (temp("old_app"), temp("new_app"));
        let now = 1_800_000_000;
        req(&old, now, json!({"op": "demo"}));
        req(&old, now, json!({"op": "path", "purpose": "ielts", "minutes": 15, "examIn": 90, "level": "B2"}));
        let own = json!({"op": "own_save", "text": "go stargazing", "vi": "đi ngắm sao", "en": "to go out and look at the stars",
            "samples": [{"en": "We go stargazing in summer.", "vi": "Mùa hè chúng tôi đi ngắm sao."}], "sounds": []});
        let id = req(&old, now + 1, own)["id"].clone();
        assert!(id.is_string());
        req(&old, now + 2, json!({"op": "pass", "id": id}));
        let file = req(&old, now + 3, json!({"op": "backup"}))["backup"].clone();
        for list in ["progress", "own", "path"] {
            assert!(!file["state"][list].is_null() && file["state"][list] != json!({}) && file["state"][list] != json!([]), "{list}");
        }

        assert_eq!(req(&new, now + 60, json!({"op": "today"}))["onboarded"], false);
        assert_eq!(req(&new, now + 61, json!({"op": "restore", "remote": file}))["ok"], true);
        let back = req(&new, now + 62, json!({"op": "backup"}))["backup"].clone();
        assert_eq!(back["state"], file["state"]);
    }

    fn stargazing() -> Value {
        json!({"op": "own_save", "text": "go stargazing", "vi": "đi ngắm sao", "en": "to go out and look at the stars",
            "samples": [{"en": "We go stargazing in summer.", "vi": "Mùa hè chúng tôi đi ngắm sao."}], "sounds": []})
    }

    fn copy(dir: &str, now: i64) -> Value {
        req(dir, now, json!({"op": "backup"}))["backup"].clone()
    }

    fn own_ids(dir: &str, now: i64) -> Vec<Value> {
        copy(dir, now)["state"]["own"].as_array().unwrap().iter().map(|o| o["id"].clone()).collect()
    }

    #[test]
    fn a_restore_revives_a_deleted_word_on_every_phone() {
        let (a, b) = (temp("revive_a"), temp("revive_b"));
        let now = 1_800_000_000;
        req(&a, now, json!({"op": "profile", "level": "B1", "topics": ["vstep"]}));
        let id = req(&a, now + 1, stargazing())["id"].clone();
        req(&a, now + 2, json!({"op": "pass", "id": id}));
        let file = copy(&a, now + 3);
        req(&a, now + 10, json!({"op": "own_remove", "id": id}));
        req(&b, now + 11, json!({"op": "merge", "remote": copy(&a, now + 11)}));

        req(&a, now + 12, json!({"op": "merge", "remote": file}));
        assert!(own_ids(&a, now + 13).is_empty(), "gộp thường không làm từ đã xóa sống lại");

        req(&a, now + 20, json!({"op": "restore", "remote": file}));
        assert_eq!(own_ids(&a, now + 21), [id.clone()]);
        // Máy b vẫn còn dấu xóa cũ.
        req(&a, now + 22, json!({"op": "merge", "remote": copy(&b, now + 22)}));
        assert_eq!(own_ids(&a, now + 23), [id.clone()]);
        req(&b, now + 24, json!({"op": "merge", "remote": copy(&a, now + 24)}));
        assert_eq!(own_ids(&b, now + 25), [id.clone()]);
        let cards = req(&b, now + 26, json!({"op": "library"}))["cards"].clone();
        assert_eq!(cards.as_array().unwrap().iter().find(|c| c["id"] == id).unwrap()["rank"], 1, "mức nhớ cũng trở lại");

        req(&b, now + 30, json!({"op": "own_remove", "id": id}));
        req(&a, now + 31, json!({"op": "merge", "remote": copy(&b, now + 31)}));
        assert!(own_ids(&a, now + 32).is_empty(), "xóa lại sau khi khôi phục vẫn có hiệu lực");
    }

    #[test]
    fn a_restore_never_doubles_a_word() {
        let (a, b) = (temp("double_a"), temp("double_b"));
        let now = 1_800_000_000;
        // Xóa rồi thêm lại đúng từ đó.
        let first = req(&a, now + 1, stargazing())["id"].clone();
        let file = copy(&a, now + 2);
        req(&a, now + 10, json!({"op": "own_remove", "id": first}));
        req(&a, now + 100, stargazing());
        req(&a, now + 101, json!({"op": "restore", "remote": file}));
        assert_eq!(own_ids(&a, now + 102).len(), 1);

        // Hai máy cùng thêm một từ, đã nhập làm một, rồi khôi phục bản có mã bị nhập.
        req(&b, now + 200, stargazing());
        let theirs = copy(&b, now + 201);
        req(&a, now + 202, json!({"op": "merge", "remote": theirs}));
        let kept = own_ids(&a, now + 203);
        assert_eq!(kept.len(), 1);
        for (n, old) in [&file, &theirs].into_iter().enumerate() {
            req(&a, now + 300 + n as i64, json!({"op": "restore", "remote": old}));
            assert_eq!(own_ids(&a, now + 310), kept);
        }
    }

    #[test]
    fn a_restore_after_a_reset_brings_the_path_back() {
        let d = temp("undo_reset");
        let now = 1_800_000_000;
        req(&d, now, json!({"op": "path", "purpose": "ielts", "minutes": 15, "examIn": 90, "level": "B2"}));
        let file = copy(&d, now + 1);
        req(&d, now + 2, json!({"op": "reset"}));
        assert_eq!(req(&d, now + 3, json!({"op": "today"}))["onboarded"], false);
        req(&d, now + 4, json!({"op": "restore", "remote": file}));
        let t = req(&d, now + 5, json!({"op": "today"}));
        assert_eq!((&t["onboarded"], &t["level"], &t["path"]["purpose"]), (&json!(true), &json!("B2"), &json!("ielts")));
    }

    #[test]
    fn another_account_never_mixes_with_the_previous_one() {
        let (a, b) = (temp("owner_a"), temp("owner_b"));
        let now = 1_800_000_000;
        let learn = |d: &str, topic: &str, t: i64| {
            req(d, t, json!({"op": "profile", "level": "B1", "topics": [topic]}));
            let id = req(d, t, json!({"op": "today"}))["new"][0]["id"].clone();
            req(d, t + 1, json!({"op": "pass", "id": id}));
            id
        };
        let rank = |d: &str, id: &Value| {
            req(d, now + 50, json!({"op": "library"}))["cards"].as_array().unwrap().iter().find(|c| c["id"] == *id).unwrap()["rank"].clone()
        };
        let (mine, theirs) = (learn(&a, "vstep", now), learn(&b, "psy", now));
        // Máy A từng xóa hết sau khi B học. Lần xóa đó không được lan sang tài khoản của B.
        req(&a, now + 5, json!({"op": "reset"}));
        let mine = if mine == theirs { mine } else { learn(&a, "vstep", now + 6) };
        let file = req(&b, now + 10, json!({"op": "backup"}))["backup"].clone();
        req(&a, now + 11, json!({"op": "look", "minutes": 30}));

        assert!(req(&a, now + 12, json!({"op": "adopt", "remote": {}}))["error"].is_string());
        assert_eq!(rank(&a, &mine), 1, "bản lỗi thì giữ nguyên");
        assert_eq!(req(&a, now + 13, json!({"op": "adopt", "remote": file}))["ok"], true);
        assert_eq!((rank(&a, &theirs), rank(&a, &mine)), (json!(1), json!(0)));
        assert_eq!(req(&a, now + 14, json!({"op": "today"}))["minutes"], 30);
        let sent = req(&a, now + 15, json!({"op": "merge", "remote": file}));
        assert_eq!(sent["changed"], false);
        let dir = Path::new(&a);
        assert!(dir.join(PREVIOUS).exists());

        assert_eq!(req(&a, now + 16, json!({"op": "adopt"}))["ok"], true);
        assert!(!dir.join(SPARE).exists(), "bản dự phòng của người trước phải bị bỏ");
        assert_eq!(req(&a, now + 17, json!({"op": "today"}))["onboarded"], false);
        assert_eq!(rank(&a, &theirs), 0);
    }

    #[test]
    fn bad_input_does_not_crash() {
        let d = temp("bad");
        assert!(call("không phải json")["error"].is_string());
        assert!(req(&d, 0, json!({"op": "lạ"}))["error"].is_string());
        assert!(req(&d, 0, json!({"op": "answer", "id": "zz"}))["error"].is_string());
        assert_eq!(req(&d, 0, json!({"op": "review", "queue": ["zz"], "last": "zz"})), json!({"queue": []}));
        let c = CString::new("{}").unwrap();
        unsafe { vocab_free(vocab_call(c.as_ptr())) };
    }
}
