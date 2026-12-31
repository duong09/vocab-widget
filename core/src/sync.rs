//! Gộp tiến độ của cùng một người học từ nhiều máy, và đọc, ghi bản sao lưu.
//!
//! Mỗi máy học trên trạng thái của chính nó. Khi có bản của máy khác thì gộp từng mục, nên không máy nào ghi đè máy nào.
//! Gộp theo thứ tự nào, bao nhiêu lần cũng ra một kết quả. `pin`, cách trình bày và chế độ của widget là riêng từng máy.

use crate::deck;
use crate::engine::{hash, DayLog, Plan, Progress, State};
use crate::exam::Attempt;
use crate::phrases::Own;
use crate::text;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet};

/// Tăng số này khi bản cũ của app không còn hiểu đúng dữ liệu mới. Bản cũ gặp số lớn hơn thì không gộp.
pub const SCHEMA: u64 = 1;
const APP: &str = "sumhy";

type Log = BTreeMap<i64, DayLog>;

/// Thông tin chỉ dùng để gộp. Các mốc là giờ Unix, 0 là dữ liệu có từ trước khi biết gộp.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Meta {
    pub device: String,
    /// Lần xóa hết tiến độ gần nhất. Tiến độ có trước lần xóa đó bị bỏ ở mọi máy.
    pub era: i64,
    pub profile_at: i64,
    pub goal_at: i64,
    pub plan_made: i64,
    pub plan_at: i64,
    pub touched: BTreeMap<String, i64>,
    pub own_at: BTreeMap<String, i64>,
    /// Từ tự thêm đã xóa, giữ lại để máy khác không làm nó hiện lại.
    pub own_gone: BTreeMap<String, i64>,
    /// Từ bị nhập vào một từ giống nó ở máy khác: mã cũ tới mã còn giữ.
    pub own_same: BTreeMap<String, String>,
    pub draft_at: BTreeMap<String, i64>,
    /// Nhật ký của các máy khác. Mỗi máy chỉ ghi phần của mình nên cộng lại không bị trùng.
    pub logs: BTreeMap<String, Log>,
}

fn at(times: &BTreeMap<String, i64>, id: &str) -> i64 {
    times.get(id).copied().unwrap_or(0)
}

fn text_of<T: Serialize>(v: &T) -> String {
    serde_json::to_string(v).unwrap_or_default()
}

/// Các khóa có giá trị khác nhau ở hai bảng.
fn changed<T>(a: &BTreeMap<String, T>, b: &BTreeMap<String, T>, same: impl Fn(&T, &T) -> bool) -> Vec<String> {
    a.keys()
        .chain(b.keys())
        .collect::<BTreeSet<_>>()
        .into_iter()
        .filter(|k| !matches!((a.get(*k), b.get(*k)), (Some(x), Some(y)) if same(x, y)))
        .cloned()
        .collect()
}

/// Ghi giờ cho mọi mục mà một lệnh vừa đổi, bằng cách so trạng thái trước và sau lệnh đó.
pub fn stamp(before: &State, after: &mut State, reset: bool, now: i64) {
    if reset {
        after.sync = Meta {
            device: before.sync.device.clone(),
            era: now.max(before.sync.era + 1),
            own_at: before.sync.own_at.clone(),
            own_gone: before.sync.own_gone.clone(),
            own_same: before.sync.own_same.clone(),
            ..Default::default()
        };
    }
    // Chỉ hiện ra trên widget thì chưa phải là học.
    let same = |a: &Progress, b: &Progress| Progress { shown_day: 0, ..a.clone() } == Progress { shown_day: 0, ..b.clone() };
    if !reset {
        for id in changed(&before.progress, &after.progress, same) {
            after.sync.touched.insert(id, now);
        }
    }
    let list = |s: &State| -> BTreeMap<String, Own> { s.own.iter().map(|o| (o.id.clone(), o.clone())).collect() };
    let own = list(after);
    for id in changed(&list(before), &own, |a, b| a == b) {
        if own.contains_key(&id) {
            after.sync.own_gone.remove(&id);
            after.sync.own_at.insert(id, now);
        } else {
            after.sync.own_at.remove(&id);
            after.sync.touched.remove(&id);
            after.sync.own_gone.insert(id, now);
        }
    }
    for id in changed(&before.exam_drafts, &after.exam_drafts, |a, b| a == b) {
        after.sync.draft_at.insert(id, now);
    }
    let profile = |s: &State| (s.onboarded, s.level.clone(), s.topics.clone(), s.path.clone());
    if profile(before) != profile(after) {
        after.sync.profile_at = now;
    }
    if (before.goal, before.goal_day) != (after.goal, after.goal_day) {
        after.sync.goal_at = now;
    }
    let day = |s: &State| s.plan.as_ref().map(|p| p.day);
    if day(before) != day(after) {
        after.sync.plan_made = now;
        after.sync.plan_at = 0;
    } else if before.plan != after.plan {
        after.sync.plan_at = now;
    }
}

/// Bên đã lùi mốc nhiều lần hơn thì thắng, nếu không bản cũ trên mạng sẽ trả cụm vừa quên về mốc cao.
/// Lùi bằng nhau thì giữ mức cao hơn, cùng mức thì lấy lần học gần nhất.
fn join_progress(a: (&Progress, i64), b: (&Progress, i64)) -> (Progress, i64) {
    let key = |(p, t): (&Progress, i64)| (p.falls, p.class, t, text_of(&Progress { shown_day: 0, lapses: 0, ..p.clone() }));
    let (win, lose) = if key(a) >= key(b) { (a, b) } else { (b, a) };
    let mut p = win.0.clone();
    p.shown_day = p.shown_day.max(lose.0.shown_day);
    if (p.falls, p.class) == (lose.0.falls, lose.0.class) {
        p.lapses = p.lapses.max(lose.0.lapses);
    }
    (p, win.1)
}

fn put_progress(s: &mut State, id: &str, p: &Progress, touched: i64) {
    let (p, t) = match s.progress.get(id) {
        Some(mine) => join_progress((mine, at(&s.sync.touched, id)), (p, touched)),
        None => (p.clone(), touched),
    };
    s.progress.insert(id.into(), p);
    if t > 0 {
        s.sync.touched.insert(id.into(), t);
    }
}

fn join_log(into: &mut Log, other: Log) {
    for (day, l) in other {
        let e = into.entry(day).or_default();
        e.passed = e.passed.max(l.passed);
        e.reviewed = e.reviewed.max(l.reviewed);
        e.asked = e.asked.max(l.asked);
        e.missed = e.missed.max(l.missed);
    }
}

fn join_times(into: &mut BTreeMap<String, i64>, other: &BTreeMap<String, i64>) {
    for (id, t) in other {
        let e = into.entry(id.clone()).or_insert(*t);
        *e = (*e).max(*t);
    }
}

/// Cùng một lần nộp thì giữ một. Lần còn giữ câu trả lời là lần mới nhất của đề đó ở máy nộp.
fn join_exams(a: Vec<Attempt>, b: Vec<Attempt>) -> Vec<Attempt> {
    let mut found: BTreeMap<String, Attempt> = BTreeMap::new();
    for x in a.into_iter().chain(b) {
        let key = text_of(&Attempt { answers: BTreeMap::new(), ..x.clone() });
        match found.get_mut(&key) {
            Some(y) if x.answers.is_empty() => y.answers.clear(),
            Some(_) => {}
            None => {
                found.insert(key, x);
            }
        }
    }
    let mut list: Vec<(String, Attempt)> = found.into_iter().collect();
    list.sort_by(|(k, x), (l, y)| (x.day, !x.answers.is_empty(), k).cmp(&(y.day, !y.answers.is_empty(), l)));
    let mut seen = BTreeSet::new();
    for (_, x) in list.iter_mut().rev() {
        if !seen.insert(x.exam.clone()) {
            x.answers.clear();
        }
    }
    list.into_iter().map(|(_, x)| x).collect()
}

impl State {
    /// Bản gửi cho máy khác hoặc ghi ra tệp sao lưu: bỏ phần riêng của máy này.
    pub fn shared(&self) -> State {
        let mut s = State {
            pin: None,
            home_look: None,
            lock_look: None,
            minutes: 0,
            quiz_mode: false,
            offset: 0,
            offset_day: 0,
            reading: None,
            tidied: true,
            lengthened: true,
            ..self.clone()
        };
        let log = std::mem::take(&mut s.log);
        let device = std::mem::take(&mut s.sync.device);
        if !log.is_empty() {
            s.sync.logs.insert(device, log);
        }
        s
    }

    /// Bỏ các số 0 trong tiến độ, vì lúc đọc thiếu mục nào thì mục đó là 0.
    pub fn envelope(&self, now: i64) -> Value {
        let mut state = json!(self.shared());
        for p in state["progress"].as_object_mut().into_iter().flat_map(|m| m.values_mut()) {
            if let Some(p) = p.as_object_mut() {
                p.retain(|k, v| k != "steps" && *v != json!(0));
            }
        }
        json!({"app": APP, "schema": SCHEMA, "made": now, "state": state})
    }

    /// Gộp bản của máy khác vào máy này.
    pub fn merge(&mut self, mut other: State) {
        // Bên chưa xóa tiến độ sau lần xóa gần nhất thì bỏ phần đã học, giữ từ tự thêm và hồ sơ.
        let era = self.sync.era.max(other.sync.era);
        for s in [&mut *self, &mut other] {
            if s.sync.era < era {
                s.forget(era);
            }
        }
        self.seed = if other.seed == 0 { self.seed } else { self.seed.min(other.seed) };
        self.merge_profile(&other);
        self.merge_plan(&other);
        for (id, p) in &other.progress {
            put_progress(self, id, p, at(&other.sync.touched, id));
        }
        deck::join(&mut self.saved, &other.saved);
        deck::join(&mut self.weak, &other.weak);
        self.merge_own(&other);
        for (id, t) in &other.sync.draft_at {
            let mine = (at(&self.sync.draft_at, id), text_of(&self.exam_drafts.get(id)));
            if (*t, text_of(&other.exam_drafts.get(id))) > mine {
                match other.exam_drafts.get(id) {
                    Some(d) => self.exam_drafts.insert(id.clone(), d.clone()),
                    None => self.exam_drafts.remove(id),
                };
            }
        }
        for (id, d) in &other.exam_drafts {
            if !other.sync.draft_at.contains_key(id) && !self.sync.draft_at.contains_key(id) {
                let mine = self.exam_drafts.entry(id.clone()).or_insert_with(|| d.clone());
                if text_of(d) > text_of(mine) {
                    *mine = d.clone();
                }
            }
        }
        join_times(&mut self.sync.draft_at, &other.sync.draft_at);
        self.exams = join_exams(std::mem::take(&mut self.exams), other.exams);
        for (id, day) in other.reads {
            let e = self.reads.entry(id).or_insert(day);
            *e = (*e).max(day);
        }
        for m in other.vocab {
            match self.vocab.iter_mut().find(|x| x.day == m.day) {
                Some(x) if text_of(x) < text_of(&m) => *x = m,
                Some(_) => {}
                None => self.vocab.push(m),
            }
        }
        self.vocab.sort_by_key(|m| m.day);
        if (other.cleared.len(), &other.cleared) > (self.cleared.len(), &self.cleared) {
            self.cleared = other.cleared;
        }
        for (device, log) in std::mem::take(&mut other.sync.logs) {
            if device == self.sync.device {
                join_log(&mut self.log, log);
            } else {
                join_log(self.sync.logs.entry(device).or_default(), log);
            }
        }
        // Bản nhận về đã dọn rồi. Dọn lại theo nhật ký của riêng máy này sẽ xóa nhầm cụm học ở máy khác.
        self.tidied = true;
        self.lengthened = true;
        self.fix_plan();
    }

    fn forget(&mut self, era: i64) {
        self.progress.clear();
        self.log.clear();
        self.plan = None;
        self.pin = None;
        self.goal = 0;
        self.goal_day = 0;
        self.cleared.clear();
        self.reading = None;
        self.reads.clear();
        self.vocab.clear();
        self.exams.clear();
        self.exam_drafts.clear();
        self.weak.clear();
        self.sync = Meta {
            device: std::mem::take(&mut self.sync.device),
            era,
            profile_at: self.sync.profile_at,
            own_at: std::mem::take(&mut self.sync.own_at),
            own_gone: std::mem::take(&mut self.sync.own_gone),
            own_same: std::mem::take(&mut self.sync.own_same),
            ..Default::default()
        };
    }

    fn merge_profile(&mut self, other: &State) {
        let profile = |s: &State| (s.sync.profile_at, s.onboarded, s.level.clone(), s.topics.clone(), s.path.clone());
        if profile(other) > profile(self) {
            (self.sync.profile_at, self.onboarded, self.level, self.topics, self.path) = profile(other);
        }
        let goal = |s: &State| (s.goal_day, s.sync.goal_at, s.goal);
        if goal(other) > goal(self) {
            (self.goal_day, self.sync.goal_at, self.goal) = goal(other);
        }
    }

    /// Cùng một ngày thì lấy bộ từ người học vừa đổi, không ai đổi thì lấy bộ có trước để từ trong ngày không nhảy.
    fn merge_plan(&mut self, other: &State) {
        let key = |s: &State| {
            let m = &s.sync;
            (s.plan.as_ref().map(|p| p.day), m.plan_at, Reverse(m.plan_made), text_of(&s.plan))
        };
        if key(other) > key(self) {
            self.plan = other.plan.clone();
            self.sync.plan_at = other.sync.plan_at;
            self.sync.plan_made = other.sync.plan_made;
        }
    }

    fn merge_own(&mut self, other: &State) {
        let mut all: BTreeMap<String, Own> = self.own.drain(..).map(|o| (o.id.clone(), o)).collect();
        for o in &other.own {
            let theirs = (at(&other.sync.own_at, &o.id), text_of(o));
            let mine = all.get(&o.id).map(|m| (at(&self.sync.own_at, &o.id), text_of(m)));
            if mine.is_none_or(|m| theirs > m) {
                all.insert(o.id.clone(), o.clone());
            }
        }
        join_times(&mut self.sync.own_at, &other.sync.own_at);
        join_times(&mut self.sync.own_gone, &other.sync.own_gone);
        for (id, same) in &other.sync.own_same {
            // Luôn nhập vào mã nhỏ hơn, nên chuỗi mã không thể đi vòng.
            let mine = self.sync.own_same.entry(id.clone()).or_insert_with(|| same.clone());
            if same < mine {
                mine.clone_from(same);
            }
        }
        let meta = &self.sync;
        all.retain(|id, _| meta.own_gone.get(id).is_none_or(|t| at(&meta.own_at, id) > *t));

        // Hai máy cùng thêm một từ thì giữ từ có trước và nhập tiến độ của từ kia vào.
        let mut first: BTreeMap<String, String> = BTreeMap::new();
        for (id, o) in &all {
            let key = text::tokens(&o.text).join(" ");
            let Some(keep) = first.get(&key).cloned() else {
                first.insert(key, id.clone());
                continue;
            };
            let gone = at(&self.sync.own_at, id) + 1;
            self.sync.own_gone.insert(id.clone(), gone);
            self.sync.own_same.insert(id.clone(), keep);
        }
        let kept: BTreeSet<String> = first.into_values().collect();
        self.own = all.into_values().filter(|o| kept.contains(&o.id)).collect();
        self.sync.own_gone.retain(|id, _| !kept.contains(id));
        self.sync.own_same.retain(|id, _| !kept.contains(id));
        // Nối thẳng tới mã cuối, để gộp qua máy trung gian hay gộp thẳng đều ra một bảng.
        let same = &self.sync.own_same;
        let last = |id: &String| std::iter::successors(Some(id), |x| same.get(*x)).last().cloned();
        self.sync.own_same = same.keys().filter_map(|id| Some((id.clone(), last(id)?))).collect();
        let gone: Vec<String> = self.sync.own_gone.keys().cloned().collect();
        for id in gone {
            let touched = self.sync.touched.remove(&id).unwrap_or(0);
            self.sync.own_at.remove(&id);
            let keep = self.own_now(&id);
            deck::rename(&mut self.saved, &id, keep.as_deref());
            deck::rename(&mut self.weak, &id, keep.as_deref());
            if let (Some(p), Some(keep)) = (self.progress.remove(&id), keep) {
                put_progress(self, &keep, &p, touched);
            }
        }
    }

    /// Mã đang dùng của một cụm. Trống khi từ đó đã xóa.
    fn own_now(&self, id: &str) -> Option<String> {
        let mut now = id;
        while self.sync.own_gone.contains_key(now) {
            now = self.sync.own_same.get(now)?;
        }
        Some(now.into())
    }

    /// Bộ từ của ngày phải khớp với tiến độ vừa gộp: cụm học hôm nay ở máy kia đứng đầu, cụm đã học từ trước thì bỏ.
    fn fix_plan(&mut self) {
        if self.pin.as_ref().is_some_and(|p| self.own_now(&p.id).is_none_or(|id| id != p.id)) {
            self.pin = None;
        }
        let Some(Plan { day, order, old, goal }) = self.plan.take() else { return };
        let class = |id: &String| self.progress.get(id).map_or(0, |p| p.class);
        let today = |id: &String| self.progress.get(id).is_some_and(|p| p.class > 0 && p.passed_day == day);
        // Một cụm chỉ xuất hiện một lần, kể cả khi hai mã vừa nhập làm một.
        let pick = |list: Vec<String>, wanted: &dyn Fn(&String) -> bool| -> Vec<String> {
            let mut seen = BTreeSet::new();
            list.iter().filter_map(|id| self.own_now(id)).filter(|id| wanted(id) && seen.insert(id.clone())).collect()
        };
        let mut all: Vec<String> = self.progress.keys().filter(|id| today(id)).cloned().collect();
        all.extend(pick(order, &|id| class(id) == 0));
        let old = pick(old, &|id| class(id) > 0 && !today(id));
        self.plan = Some(Plan { day, order: all, old, goal });
    }
}

/// Chuẩn bị bản sao lưu `backup` để khôi phục vào `mine`: lấy lại những gì người học đã xóa sau khi sao lưu.
pub fn revive(mine: &State, backup: &mut State, now: i64) {
    for o in &backup.own {
        // Từ đã nhập vào một từ giống nó thì vẫn còn dưới mã kia, làm sống lại sẽ thành hai.
        if mine.sync.own_same.contains_key(&o.id) {
            continue;
        }
        // Giờ mới hơn dấu xóa thì từ còn lại cả khi gộp với máy vẫn giữ dấu xóa đó.
        if let Some(gone) = mine.sync.own_gone.get(&o.id) {
            backup.sync.own_at.insert(o.id.clone(), now.max(gone + 1));
        }
    }
    // Vừa xóa hết thì hồ sơ trống lại mới hơn hồ sơ trong bản sao lưu.
    if backup.onboarded && !mine.onboarded {
        backup.sync.profile_at = backup.sync.profile_at.max(mine.sync.profile_at + 1);
    }
}

/// Đọc bản của máy khác hoặc tệp sao lưu.
pub fn open(v: &Value) -> Result<State, Value> {
    if v["app"] != APP {
        return Err(json!({"error": "Đây không phải tệp sao lưu của Sumhy."}));
    }
    if v["schema"].as_u64().is_none_or(|n| n > SCHEMA) {
        return Err(json!({"error": "Dữ liệu này từ bản mới hơn. Bạn cập nhật app rồi thử lại nhé.", "newer": true}));
    }
    serde_json::from_value(v["state"].clone()).map_err(|_| json!({"error": "Dữ liệu sao lưu bị hỏng."}))
}

pub fn new_device(seed: u64, nanos: u64) -> String {
    format!("{:08x}", hash(seed ^ nanos, "device") as u32)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::engine::Clock;
    use crate::phrases::OwnSample;

    const DAY0: i64 = 20_000;

    fn clock(day: i64, secs: i64) -> Clock {
        Clock { now: (DAY0 + day) * 86_400 + secs, tz: 0 }
    }

    /// Chạy một việc như app làm: đổi trạng thái rồi ghi giờ.
    fn act(s: &mut State, c: Clock, f: impl FnOnce(&mut State)) {
        let before = s.clone();
        f(s);
        stamp(&before, s, false, c.now);
    }

    fn learner(device: &str, seed: u64) -> State {
        let mut s = State { seed, ..Default::default() };
        s.sync.device = device.into();
        s
    }

    fn started(device: &str, seed: u64) -> State {
        let mut s = learner(device, seed);
        act(&mut s, clock(0, 0), |s| s.set_profile("B1", vec!["vstep".into()], clock(0, 0)));
        s
    }

    fn own(id: &str, text: &str) -> Own {
        let samples = vec![OwnSample { en: format!("We {text}."), ..Default::default() }];
        Own { id: id.into(), text: text.into(), vi: "x".into(), en: "x".into(), samples, ..Default::default() }
    }

    fn joined(a: &State, b: &State) -> State {
        let mut m = a.clone();
        m.merge(open(&b.envelope(0)).unwrap());
        m
    }

    fn view(s: &State) -> Value {
        json!(s.shared())
    }

    #[test]
    fn a_new_phone_gets_everything() {
        let mut a = started("a", 7);
        let id = a.new_ids(DAY0)[0].clone();
        act(&mut a, clock(0, 5), |s| assert!(s.pass(&id, clock(0, 5))));
        act(&mut a, clock(0, 6), |s| s.save_own(own("u1-0", "zorb"), clock(0, 6)));
        let b = joined(&learner("b", 3), &a);
        assert!(b.onboarded && b.level == "B1");
        assert_eq!((b.prog(&id).class, b.own.len()), (1, 1));
        assert_eq!(b.sync.logs["a"][&DAY0].passed, 1);
        assert_eq!(b.new_ids(DAY0), a.new_ids(DAY0));
        assert!(b.log.is_empty(), "nhật ký của máy a không tính cho máy b");
    }

    #[test]
    fn words_learned_offline_on_two_phones_are_all_kept() {
        let a0 = started("a", 7);
        let (mut a, mut b) = (a0.clone(), joined(&learner("b", 9), &a0));
        let ids = a.new_ids(DAY0);
        for id in &ids[..2] {
            act(&mut a, clock(0, 50), |s| assert!(s.pass(id, clock(0, 50))));
        }
        act(&mut b, clock(0, 60), |s| assert!(s.pass(&ids[2], clock(0, 60))));
        let (x, y) = (joined(&a, &b), joined(&b, &a));
        for s in [&x, &y] {
            assert!(ids[..3].iter().all(|id| s.prog(id).class == 1 && s.new_ids(DAY0).contains(id)));
            assert_eq!(s.shared().sync.logs.values().map(|l| l[&DAY0].passed).sum::<u32>(), 3);
        }
        assert_eq!(view(&x), view(&y));
    }

    #[test]
    fn a_higher_level_wins_over_a_later_wrong_answer() {
        let high = Progress { class: 4, due_day: 60, ..Default::default() };
        let late = Progress { class: 3, due_day: 20, lapses: 2, shown_day: 9, ..Default::default() };
        let (p, t) = join_progress((&high, 10), (&late, 99));
        assert_eq!((p.class, p.due_day, p.lapses, p.shown_day, t), (4, 60, 0, 9, 10));
        let same = Progress { class: 4, due_day: 30, lapses: 1, ..Default::default() };
        assert_eq!(join_progress((&high, 10), (&same, 99)).0.due_day, 30);
    }

    #[test]
    fn a_step_back_survives_an_older_copy() {
        let mut a = started("a", 7);
        let id = a.new_ids(DAY0)[0].clone();
        act(&mut a, clock(0, 1), |s| assert!(s.pass(&id, clock(0, 1))));
        for d in [3, 7] {
            for n in 0..3 {
                act(&mut a, clock(d, n), |s| assert!(s.answer(&id, &id, clock(d, n), false).is_some()));
            }
        }
        let older = joined(&learner("b", 9), &a);
        assert_eq!(older.prog(&id).class, 3);
        act(&mut a, clock(30, 0), |s| assert!(s.answer(&id, "x", clock(30, 0), false).is_some()));
        let (x, y) = (joined(&a, &older), joined(&older, &a));
        assert_eq!((x.prog(&id).class, y.prog(&id).class), (2, 2));
        assert_eq!(view(&x), view(&y));
        assert_eq!(view(&joined(&x, &older)), view(&x), "gộp lại lần nữa không đổi");
    }

    #[test]
    fn joining_progress_ignores_the_order() {
        let p = |falls, class, lapses| Progress { falls, class, lapses, ..Default::default() };
        let all = [(p(1, 1, 1), 5), (p(0, 1, 3), 9), (p(0, 2, 0), 2), (p(1, 1, 2), 3), (p(1, 3, 0), 1), (p(2, 1, 1), 1)];
        let join = |a: &(Progress, i64), b: &(Progress, i64)| join_progress((&a.0, a.1), (&b.0, b.1));
        for a in &all {
            for b in &all {
                assert_eq!(join(a, b), join(b, a));
                for c in &all {
                    assert_eq!(join(&join(a, b), c), join(a, &join(b, c)));
                }
            }
        }
    }

    #[test]
    fn removed_words_do_not_come_back_and_same_words_become_one() {
        let mut a = started("a", 7);
        act(&mut a, clock(0, 1), |s| s.save_own(own("u1-0", "zorb"), clock(0, 1)));
        let mut b = joined(&learner("b", 9), &a);
        act(&mut a, clock(0, 2), |s| assert!(s.remove_own("u1-0")));
        assert!(joined(&a, &b).own.is_empty() && joined(&b, &a).own.is_empty());

        act(&mut a, clock(0, 3), |s| s.save_own(own("u3-0", "glorp"), clock(0, 3)));
        act(&mut b, clock(0, 4), |s| s.save_own(own("u4-0", "Glorp"), clock(0, 4)));
        act(&mut b, clock(0, 5), |s| assert!(s.pass("u4-0", clock(0, 5))));
        let m = joined(&a, &b);
        assert_eq!(m.own.iter().map(|o| o.id.as_str()).collect::<Vec<_>>(), ["u3-0"]);
        assert_eq!((m.prog("u3-0").class, m.prog("u4-0").class), (1, 0));
        assert_eq!(view(&m), view(&joined(&b, &a)));
    }

    #[test]
    fn clearing_progress_reaches_the_other_phone_but_keeps_own_words() {
        let mut a = started("a", 7);
        act(&mut a, clock(0, 1), |s| s.save_own(own("u1-0", "zorb"), clock(0, 1)));
        let id = a.new_ids(DAY0)[1].clone();
        act(&mut a, clock(0, 2), |s| assert!(s.pass(&id, clock(0, 2))));
        let b = joined(&learner("b", 9), &a);
        let before = a.clone();
        a = State { seed: a.seed, own: a.own.clone(), ..Default::default() };
        stamp(&before, &mut a, true, clock(0, 9).now);
        for s in [joined(&a, &b), joined(&b, &a)] {
            assert!(s.progress.values().all(|p| p.class == 0) && !s.onboarded && s.log.is_empty());
            assert_eq!(s.own.len(), 1);
        }
    }

    #[test]
    fn flashcard_decks_follow_the_learner_to_other_phones() {
        let mut a = started("a", 7);
        act(&mut a, clock(0, 1), |s| s.save_own(own("u1-0", "zorb"), clock(0, 1)));
        a.own.iter().for_each(crate::phrases::register);
        act(&mut a, clock(0, 2), |s| assert!(s.keep("u1-0", true, clock(0, 2)) && s.remember("v02", false, clock(0, 2))));
        let mut b = joined(&learner("b", 9), &a);
        assert!(b.is_saved("u1-0") && b.weak_count() == 1);
        act(&mut b, clock(0, 3), |s| assert!(s.remember("v02", true, clock(0, 3))));
        assert_eq!(joined(&a, &b).weak_count(), 0);
        act(&mut b, clock(0, 4), |s| assert!(s.remove_own("u1-0")));
        assert!(!b.is_saved("u1-0") && !joined(&a, &b).is_saved("u1-0"));
    }

    #[test]
    fn exams_keep_answers_only_for_the_last_try() {
        let try_of = |day, answers: &[(u32, &str)]| Attempt {
            exam: "e".into(),
            day,
            answers: answers.iter().map(|(n, a)| (*n, a.to_string())).collect(),
            ..Default::default()
        };
        let old = try_of(1, &[(1, "a")]);
        let new = vec![try_of(1, &[]), try_of(2, &[(1, "b")])];
        assert_eq!(join_exams(vec![old.clone()], new.clone()), new);
        assert_eq!(join_exams(new.clone(), vec![old]), new);
    }

    /// Học ngẫu nhiên trên ba máy rồi gộp theo mọi thứ tự.
    #[test]
    fn order_and_repeats_do_not_matter() {
        for round in 0..12u64 {
            let base = started("a", 40 + round);
            let mut phones = [base.clone(), joined(&learner("b", 5), &base), joined(&learner("c", 90), &base)];
            for (n, s) in phones.iter_mut().enumerate() {
                for i in 0..25u64 {
                    let r = hash(round * 1000 + n as u64 * 100 + i, "x");
                    let c = clock((i / 8) as i64, (r % 80_000) as i64);
                    act(s, c, |s| {
                        s.ensure_plan(c.day());
                        let mut ids = s.new_ids(c.day());
                        ids.extend(s.progress.keys().take(4).cloned());
                        let id = ids[r as usize / 7 % ids.len()].clone();
                        match r % 8 {
                            6 => drop(s.keep(&id, r.is_multiple_of(3), c)),
                            7 => drop(s.remember(&id, r.is_multiple_of(3), c)),
                            0 => s.set_goal(3 + (r % 9) as usize, c),
                            1 => s.save_own(own(&format!("u{n}-{i}"), ["zorb", "glorp", "plim"][(r / 11 % 3) as usize]), c),
                            2 => drop(s.pass(&id, c)),
                            3 => drop(s.remove_own(&id)),
                            _ => drop(s.answer(&id, if r.is_multiple_of(5) { "sai" } else { &id }, c, false)),
                        }
                    });
                }
            }
            let [a, b, c] = &phones;
            let ab = joined(a, b);
            let differ = |x: &State, y: &State| {
                let (mut x, mut y) = (view(x), view(y));
                for v in [&mut x, &mut y] {
                    let meta = v["sync"].take();
                    v.as_object_mut().unwrap().extend(meta.as_object().unwrap().clone());
                }
                x.as_object().unwrap().keys().filter(|k| x[*k] != y[*k]).cloned().collect::<Vec<_>>()
            };
            let none: Vec<String> = vec![];
            assert_eq!(differ(&ab, &joined(b, a)), none, "đổi thứ tự, vòng {round}");
            assert_eq!(differ(&joined(&ab, b), &ab), none, "gộp lại lần nữa, vòng {round}");
            assert_eq!(differ(&joined(&ab, c), &joined(a, &joined(b, c))), none, "ba máy, vòng {round}");
        }
    }

    #[test]
    fn strange_files_are_refused() {
        assert!(open(&json!({})).is_err());
        let mut v = learner("a", 1).envelope(0);
        v["schema"] = json!(SCHEMA + 1);
        assert_eq!(open(&v).unwrap_err()["newer"], true);
    }
}
