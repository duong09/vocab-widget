//! Lộ trình riêng của người học: từ mục đích, số phút mỗi ngày và ngày thi ra số cụm mới, rồi chỉnh theo kết quả ôn.

use crate::engine::{hash, Clock, State, LAST_CLASS, MAX_GOAL};
use crate::phrases::{self, level_rank, Phrase};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::cmp::Reverse;

/// Mỗi mục đích dạy chính các chủ đề nào.
const PURPOSES: [(&str, &[&str]); 7] = [
    ("ielts", &["ielts"]),
    ("toeic", &["toeic"]),
    ("vstep", &["vstep"]),
    ("work", &["work"]),
    ("life", &["life"]),
    ("read", &["pol", "acad", "edu"]),
    ("kid", &["kid_daily", "kid_play", "kid_praise", "kid_rules", "kid_bed"]),
];
const EXAMS: [&str; 3] = ["ielts", "toeic", "vstep"];
/// Từ nền luôn đi kèm khi mới dùng app.
const BASE: [&str; 2] = ["core", "acad"];

/// Số phút mỗi ngày và số cụm mới tương ứng.
const LOADS: [(i64, usize); 4] = [(5, 3), (10, 5), (15, 8), (20, 10)];
const LEAST: usize = 3;
/// Còn nhiều cụm đến hạn hơn mức này thì chỉ học `LEAST` cụm mới.
const BACKLOG: usize = 40;
const WINDOW: i64 = 14;
/// Ít lần hỏi hơn mức này thì chưa đủ để nói học tốt hay chưa.
const ENOUGH_ASKED: u32 = 20;
/// Cứ 5 cụm mới thì mấy cụm theo mục đích chính, lúc thường và lúc sắp thi mà không kịp.
const MAIN_SHARE: usize = 3;
const EXAM_SHARE: usize = 4;
const TURN: usize = 5;

#[derive(Debug, Clone, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(default)]
pub struct Path {
    pub purpose: String,
    pub minutes: i64,
    /// Ngày thi, 0 là không có.
    pub exam_day: i64,
}

impl Path {
    fn topics(&self) -> &'static [&'static str] {
        PURPOSES.iter().find(|(name, _)| *name == self.purpose).map_or(&[], |(_, t)| t)
    }

    fn holds(&self, p: &Phrase) -> bool {
        p.topics().any(|t| self.topics().contains(&t))
    }

    fn load(&self) -> usize {
        LOADS.iter().rev().find(|(m, _)| *m <= self.minutes).map_or(LEAST, |(_, n)| *n)
    }
}

/// Vì sao hôm nay học chừng đó cụm mới.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Pace {
    Plain,
    Backlog,
    Hard,
    Well,
}

impl Pace {
    fn apply(self, load: usize) -> usize {
        match self {
            Pace::Plain => load,
            Pace::Backlog => LEAST,
            Pace::Hard => load.saturating_sub(2).max(LEAST),
            Pace::Well => (load + 1).min(MAX_GOAL),
        }
    }

    fn reason(self) -> &'static str {
        match self {
            Pace::Plain => "Vừa với số phút bạn chọn mỗi ngày.",
            Pace::Backlog => "Đang có nhiều cụm chờ ôn, nên app bớt cụm mới để bạn ôn kịp.",
            Pace::Hard => "Hai tuần qua bạn quên khá nhiều cụm cũ, nên app bớt cụm mới.",
            Pace::Well => "Hai tuần qua bạn nhớ rất tốt, nên app thêm một cụm mới.",
        }
    }
}

impl State {
    /// Lập hoặc sửa lộ trình. `exam_in` là số ngày tới kỳ thi, 0 là không thi.
    pub fn set_path(&mut self, purpose: &str, minutes: i64, exam_in: i64, level: &str, clock: Clock) -> bool {
        let Some((name, main)) = PURPOSES.iter().find(|(name, _)| *name == purpose) else { return false };
        let day = clock.day();
        let exam_day = if EXAMS.contains(name) && exam_in > 0 { day + exam_in } else { 0 };
        let mut topics = if self.onboarded { self.topics.clone() } else { BASE.map(String::from).to_vec() };
        for t in *main {
            if !topics.iter().any(|x| x == t) {
                topics.push(t.to_string());
            }
        }
        self.path = Some(Path { purpose: purpose.into(), minutes, exam_day });
        // Mục tiêu chọn tay của hôm nay nhường cho lộ trình mới.
        self.goal_day = 0;
        let level = if level.is_empty() { self.level.clone() } else { level.into() };
        self.set_profile(&level, topics, clock);
        true
    }

    /// Tỉ lệ nhớ được khi hỏi cụm đến hạn trong hai tuần trước hôm nay, tính trên mọi máy.
    fn recall(&self, day: i64) -> Option<f64> {
        let logs = self.sync.logs.values().chain([&self.log]);
        let (asked, missed) = logs
            .flat_map(|l| l.range(day - WINDOW..day))
            .fold((0, 0), |(a, m), (_, d)| (a + d.asked, m + d.missed));
        (asked >= ENOUGH_ASKED).then(|| 1.0 - f64::from(missed.min(asked)) / f64::from(asked))
    }

    fn rhythm(&self, day: i64) -> Pace {
        if self.progress.keys().filter(|id| self.is_due(id, day)).count() > BACKLOG {
            return Pace::Backlog;
        }
        match self.recall(day) {
            Some(r) if r < 0.7 => Pace::Hard,
            Some(r) if r > 0.9 => Pace::Well,
            _ => Pace::Plain,
        }
    }

    /// Số cụm mới của một ngày theo lộ trình. Trống khi chưa có lộ trình.
    pub fn daily(&self, day: i64) -> Option<usize> {
        self.path.as_ref().map(|p| self.rhythm(day).apply(p.load()))
    }

    /// Từ tự thêm chiếm tối đa một nửa số cụm mới, để thêm nhiều từ thì lộ trình vẫn đi tiếp.
    pub(crate) fn own_room(&self, day: i64) -> usize {
        self.daily(day).map_or(usize::MAX, |n| n.div_ceil(2))
    }

    fn main_left(&self, path: &Path) -> usize {
        phrases::all().iter().filter(|p| path.holds(p) && self.prog(p.id).class == 0).count()
    }

    /// Số cụm chính phải học mỗi ngày để xong trước ngày thi.
    fn need(&self, path: &Path, day: i64) -> Option<usize> {
        let days = usize::try_from(path.exam_day - day).ok().filter(|d| *d > 0)?;
        Some(self.main_left(path).div_ceil(days))
    }

    fn share(&self, path: &Path, daily: usize, day: i64) -> usize {
        let late = self.need(path, day).is_some_and(|n| n * TURN > daily * MAIN_SHARE);
        if late { EXAM_SHARE } else { MAIN_SHARE }
    }

    /// Thêm cụm mới vào `order`: cứ 5 cụm thì 3 hoặc 4 cụm theo mục đích chính, còn lại là từ nền thiếu và chủ đề phụ.
    pub(crate) fn fill_by_path(&self, path: &Path, order: &mut Vec<String>, gaps: Vec<&'static Phrase>, day: i64, seed: u64) {
        let rank = level_rank(&self.level);
        let recent = |p: &Phrase| self.rested(p.id, day);
        let mut main: Vec<&Phrase> = Vec::new();
        let mut side: Vec<&Phrase> = Vec::new();
        for p in phrases::all().iter().filter(|p| self.prog(p.id).class == 0) {
            if path.holds(p) {
                main.push(p);
            } else if self.in_topics(p) {
                side.push(p);
            }
        }
        // Lấy từ cuối danh sách, nên cụm nên học trước đứng sau cùng.
        for l in [&mut main, &mut side] {
            l.sort_by_key(|p| Reverse((!recent(p), (level_rank(p.level) - rank).abs(), hash(seed, p.id))));
        }
        let mut gaps: Vec<&Phrase> = gaps.into_iter().filter(|p| !path.holds(p)).rev().collect();
        let share = self.share(path, self.daily(day).unwrap_or(LEAST), day);
        let mut others = 0;
        for i in 0.. {
            if order.len() >= MAX_GOAL {
                break;
            }
            // Trải đều cụm chính trong mỗi lượt 5 cụm.
            let is_main = i * share % TURN < share;
            let gap_first = others % 2 == 0;
            let next = if is_main {
                main.pop().or_else(|| gaps.pop()).or_else(|| side.pop())
            } else if gap_first {
                gaps.pop().or_else(|| side.pop()).or_else(|| main.pop())
            } else {
                side.pop().or_else(|| gaps.pop()).or_else(|| main.pop())
            };
            others += usize::from(!is_main);
            let Some(p) = next else { break };
            if !order.iter().any(|o| o == p.id) {
                order.push(p.id.to_string());
            }
        }
    }

    /// Nhịp đã chốt đầu ngày. Ôn xong trong ngày làm nhịp tính lại khác đi, nhưng lời giải thích phải khớp số đã chốt.
    fn pace_of(&self, path: &Path, day: i64) -> (Pace, usize) {
        let now = self.rhythm(day);
        let fixed = self.plan.as_ref().filter(|p| p.day == day && p.goal > 0).map(|p| p.goal);
        let planned = fixed.unwrap_or_else(|| now.apply(path.load()));
        let pace = [now, Pace::Backlog, Pace::Hard, Pace::Well].into_iter().find(|p| p.apply(path.load()) == planned);
        (pace.unwrap_or(Pace::Plain), planned)
    }

    pub fn path_json(&self, day: i64) -> Value {
        let Some(path) = &self.path else { return Value::Null };
        let (daily, _) = self.goal_for(day);
        let (pace, planned) = self.pace_of(path, day);
        let (left, need) = (self.main_left(path), self.need(path, day));
        let total = phrases::all().iter().filter(|p| path.holds(p)).count();
        let share = self.share(path, planned, day);
        let known = self.progress.values().filter(|p| p.class > 0).count();
        json!({
            "purpose": path.purpose, "minutes": path.minutes, "daily": daily, "planned": planned, "reason": pace.reason(),
            "due": self.progress.keys().filter(|id| self.is_due(id, day)).count(),
            "left": left, "total": total, "known": known,
            "lasting": self.progress.values().filter(|p| p.class >= 3 && p.class <= LAST_CLASS).count(),
            "recall": self.recall(day).map(|r| (r * 100.0).round() as i64),
            "examIn": (path.exam_day > day).then_some(path.exam_day - day),
            "finishIn": (left * TURN).div_ceil(planned * share),
            "enough": need.is_none_or(|n| n * TURN <= planned * share),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::engine::{DayLog, Progress};

    const DAY: i64 = 20_000;

    fn clock() -> Clock {
        Clock { now: DAY * 86_400, tz: 0 }
    }

    fn learner(purpose: &str, minutes: i64, exam_in: i64) -> State {
        let mut s = State { seed: 7, ..Default::default() };
        assert!(s.set_path(purpose, minutes, exam_in, "B1", clock()));
        s
    }

    fn main_count(s: &State) -> usize {
        let path = s.path.clone().unwrap();
        s.new_ids(DAY).iter().filter(|id| phrases::get(id).is_some_and(|p| path.holds(p))).count()
    }

    #[test]
    fn every_purpose_has_phrases_and_sets_the_day() {
        for (name, topics) in PURPOSES {
            for t in topics {
                assert!(phrases::all().iter().any(|p| p.topics().any(|x| x == *t)), "{t} không có cụm nào");
            }
            for (minutes, n) in LOADS {
                let s = learner(name, minutes, 0);
                assert_eq!((s.new_ids(DAY).len(), s.goal_for(DAY)), (n, (n, true)), "{name} {minutes} phút");
                assert_eq!(s.goal_for(DAY + 5), (n, true), "mục tiêu giữ sang hôm sau");
            }
            let s = learner(name, 20, 0);
            assert_eq!(main_count(&s), 6, "{name}: 60% theo mục đích chính");
        }
        assert!(!State::default().set_path("lạ", 5, 0, "B1", clock()));
    }

    #[test]
    fn two_purposes_give_two_different_days() {
        let (a, b) = (learner("ielts", 15, 0), learner("kid", 15, 0));
        let same = a.new_ids(DAY).iter().filter(|id| b.new_ids(DAY).contains(id)).count();
        assert!(same <= 3, "chỉ có thể trùng ở phần từ nền: {same}");
    }

    #[test]
    fn a_close_exam_gives_more_exam_phrases_and_says_so() {
        let far = learner("ielts", 10, 3000);
        assert_eq!((far.path_json(DAY)["enough"].clone(), main_count(&far)), (json!(true), 3));
        let near = learner("ielts", 10, 10);
        assert_eq!((near.path_json(DAY)["enough"].clone(), main_count(&near)), (json!(false), 4));
        assert_eq!(near.path_json(DAY)["examIn"], 10);
        assert_eq!(learner("work", 10, 10).path_json(DAY)["examIn"], Value::Null, "không phải mục đích thi");
        assert_eq!(near.path_json(DAY + 11)["examIn"], Value::Null, "đã thi xong");
    }

    #[test]
    fn the_pace_follows_the_last_two_weeks() {
        let with = |asked, missed| {
            let mut s = learner("ielts", 15, 0);
            s.log.insert(DAY - 3, DayLog { asked, missed, ..Default::default() });
            s.daily(DAY)
        };
        assert_eq!(with(30, 15), Some(6));
        assert_eq!(with(30, 1), Some(9));
        assert_eq!(with(30, 6), Some(8));
        assert_eq!(with(10, 10), Some(8), "chưa đủ lần hỏi");
        let mut s = learner("ielts", 15, 0);
        s.log.insert(DAY - 20, DayLog { asked: 30, missed: 30, ..Default::default() });
        assert_eq!(s.daily(DAY), Some(8), "quá hai tuần thì bỏ qua");
        s.sync.logs.entry("b".into()).or_default().insert(DAY - 1, DayLog { asked: 30, missed: 30, ..Default::default() });
        assert_eq!(s.daily(DAY), Some(6), "tính cả máy kia");
    }

    #[test]
    fn a_backlog_slows_down_but_not_in_the_middle_of_the_day() {
        let mut s = learner("ielts", 15, 0);
        for p in phrases::all().iter().take(BACKLOG + 1) {
            s.progress.insert(p.id.into(), Progress { class: 1, passed_day: DAY - 4, due_day: DAY + 1, ..Default::default() });
        }
        s.ensure_plan(DAY + 1);
        assert_eq!(s.goal_for(DAY + 1), (LEAST, true));
        s.progress.values_mut().for_each(|p| p.due_day = DAY + 9);
        assert_eq!(s.goal_for(DAY + 1), (LEAST, true), "ôn xong giữa ngày thì mục tiêu không nhảy");
        let json = s.path_json(DAY + 1);
        assert_eq!((&json["planned"], &json["reason"]), (&json!(LEAST), &json!(Pace::Backlog.reason())));
        s.ensure_plan(DAY + 2);
        assert_eq!(s.goal_for(DAY + 2), (8, true));
    }

    #[test]
    fn answers_are_counted_once_a_day_for_each_due_phrase() {
        let mut s = learner("ielts", 15, 0);
        let id = phrases::all()[0].id;
        s.progress.insert(id.into(), Progress { class: 1, passed_day: DAY - 3, due_day: DAY, full_day: DAY, ..Default::default() });
        for choice in ["sai", id, "sai", id, id, id] {
            s.answer(id, choice, clock(), false);
        }
        assert_eq!((s.log[&DAY].asked, s.log[&DAY].missed), (1, 1));
    }

    #[test]
    fn many_own_words_take_half_of_the_next_day() {
        let mut s = learner("ielts", 15, 0);
        for i in 0..12 {
            let own = phrases::Own {
                id: format!("up{i:02}"),
                text: format!("zorb{i}"),
                samples: vec![phrases::OwnSample { en: format!("We zorb{i}."), ..Default::default() }],
                ..Default::default()
            };
            s.save_own(own, clock());
        }
        assert!(s.new_ids(DAY).contains(&"up11".to_string()), "từ vừa thêm vẫn học ngay hôm nay");
        s.ensure_plan(DAY + 1);
        let new = s.new_ids(DAY + 1);
        assert_eq!((new.len(), new.iter().filter(|id| id.starts_with("up")).count()), (8, 4));
    }

    #[test]
    fn a_new_path_keeps_phrases_learned_today() {
        let mut s = learner("ielts", 15, 0);
        let id = s.new_ids(DAY)[0].clone();
        s.pass(&id, clock());
        s.set_path("work", 10, 0, "", clock());
        assert_eq!((s.level.as_str(), s.new_ids(DAY)[0].as_str(), s.new_ids(DAY).len()), ("B1", id.as_str(), 5));
        assert!(s.topics.contains(&"ielts".to_string()) && s.topics.contains(&"work".to_string()));
    }
}
