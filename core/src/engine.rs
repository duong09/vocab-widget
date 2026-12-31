//! Luật của app: bộ từ trong ngày, lịch 5 phút, trắc nghiệm trên widget, mốc ghi nhớ.
//! Mọi hàm chỉ làm việc trên `State` và thời gian truyền vào, nên kiểm được trên máy tính.

use crate::phrases::{self, Own, Phrase, OWN};
use crate::vocab::Measure;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Các mức đổi cụm người học chọn được, tính bằng phút. 5 phút là mức nhỏ nhất Apple khuyên dùng.
pub const PACES: [i64; 5] = [5, 10, 15, 30, 60];
pub const DEFAULT_GOAL: usize = 10;
pub const MAX_GOAL: usize = 15;
const OLD_MIN: usize = 10;
const OLD_MAX: usize = 40;
const REST_DAYS: i64 = 7;
pub const NEEDED: u8 = 3;
/// Số ngày chờ sau khi lên từng loại, để các mốc rơi vào ngày 3, 7, 30, 90, 180 và 365.
const GAPS: [i64; 8] = [0, 3, 4, 23, 60, 90, 185, 0];
pub const LAST_CLASS: u8 = 7;
/// Cụm hay quên được hỏi thêm tối đa chừng này lần trước mỗi mốc.
const MAX_LAPSES: u8 = 3;
/// Cụm vừa quên được hỏi lại chậm nhất sau chừng này ngày.
const RELEARN_DAYS: i64 = 3;

#[derive(Debug, Clone, Copy)]
pub struct Clock {
    pub now: i64,
    /// Lệch múi giờ, tính bằng giây.
    pub tz: i64,
}

impl Clock {
    pub fn day(&self) -> i64 {
        day_of(self.now, self.tz)
    }
}

fn day_of(t: i64, tz: i64) -> i64 {
    (t + tz).div_euclid(86_400)
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Progress {
    /// Ba bài của bản thử cũ. Chỉ còn đọc để giữ tiến độ, xem `migrate`.
    pub steps: [bool; 3],
    /// 0 chưa thuộc, 1 mới thuộc, 2 nhớ 3 ngày, 3 một tuần, 4 một tháng, 5 ba tháng, 6 sáu tháng, 7 một năm.
    pub class: u8,
    pub passed_day: i64,
    pub due_day: i64,
    pub streak: u8,
    pub streak_day: i64,
    /// Ngày đã đủ 3 lần đúng liên tiếp, hôm đó không hỏi nữa.
    pub done_day: i64,
    pub shown_day: i64,
    /// Ngày tới mốc kế tiếp. Cụm hay quên có `due_day` sớm hơn, để hỏi thêm ở giữa.
    pub full_day: i64,
    /// Mức hay quên: tăng khi trả lời sai lúc đến hạn, giảm khi lên mốc mà không sai.
    pub lapses: u8,
    pub lapse_day: i64,
    /// Số lần đã lùi mốc. Máy khác còn giữ mốc cũ thì dựa vào số này để biết cụm đã bị quên sau đó, xem `sync`.
    pub falls: u32,
    /// Số lần ôn đã xong và ngày của lần gần nhất, để mỗi lần ôn dùng một câu ví dụ khác.
    pub reviews: u32,
    pub review_day: i64,
}

impl Progress {
    fn learn(&mut self, day: i64) {
        self.passed_day = day;
        self.rise(1, day);
    }

    fn rise(&mut self, class: u8, day: i64) {
        self.class = class.min(LAST_CLASS);
        self.full_day = day + GAPS[self.class as usize];
        self.plan_check(day);
    }

    /// Đã quên mà chưa ôn xong lại.
    fn forgotten(&self) -> bool {
        self.lapse_day > self.review_day
    }

    /// Quên lúc đến hạn thì lùi một mốc. Sai tiếp trước khi ôn xong lại vẫn là lần quên đó, không lùi thêm.
    fn miss(&mut self, day: i64) {
        if !self.forgotten() {
            self.class = self.class.saturating_sub(1).max(1);
            self.falls += 1;
        }
        self.lapse_day = day;
        self.lapses = (self.lapses + 1).min(MAX_LAPSES);
    }

    /// Vừa ôn xong một cụm đã quên: hỏi lại sau 1 đến 3 ngày, nhớ được thì mới lên lại mốc cũ.
    fn relearn(&mut self, day: i64) {
        self.full_day = day + (GAPS[self.class as usize] / 2).clamp(1, RELEARN_DAYS);
        self.due_day = self.full_day;
    }

    /// Lần hỏi kế tiếp: đúng ngày tới mốc, hoặc chia đều khoảng chờ khi cụm này hay quên.
    fn plan_check(&mut self, day: i64) {
        let gap = GAPS[self.class as usize] / (1 + self.lapses as i64);
        self.due_day = (day + gap.max(1)).min(self.full_day.max(day));
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Plan {
    pub day: i64,
    /// Luôn giữ tối đa 15 cụm, để đổi mục tiêu thì không phải chọn lại từ đầu.
    pub order: Vec<String>,
    pub old: Vec<String>,
    /// Số cụm mới theo lộ trình, chốt từ đầu ngày. 0 là chưa có lộ trình.
    pub goal: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Pin {
    pub slot: i64,
    pub id: String,
    pub correct: bool,
    pub streak: u8,
    pub advanced: bool,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct DayLog {
    pub passed: u32,
    pub reviewed: u32,
    /// Số cụm đến hạn đã hỏi và số cụm trả lời sai, mỗi cụm tính một lần một ngày.
    pub asked: u32,
    pub missed: u32,
}

/// Thông tin hiện trên widget và cách trình bày.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Look {
    pub phrase: bool,
    pub meaning: bool,
    pub definition: bool,
    pub example: bool,
    pub ipa: bool,
    pub kind: bool,
    /// Loại cụm đứng ở đâu: "phrase", "meaning" hoặc "definition".
    pub kind_at: String,
    pub upper: bool,
}

impl Default for Look {
    fn default() -> Self {
        Look {
            phrase: true,
            meaning: true,
            definition: true,
            example: true,
            ipa: true,
            kind: false,
            kind_at: "definition".into(),
            upper: false,
        }
    }
}

impl Look {
    /// Màn hình khóa ít chỗ nên lúc đầu không có phiên âm.
    fn lock() -> Self {
        Look { ipa: false, ..Default::default() }
    }

    /// Phải còn cụm hoặc nghĩa, nếu không widget không cho biết đang học gì.
    fn fixed(mut self) -> Self {
        self.phrase |= !self.meaning;
        self
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct State {
    pub home_look: Option<Look>,
    pub lock_look: Option<Look>,
    pub minutes: i64,
    pub seed: u64,
    pub onboarded: bool,
    pub level: String,
    pub topics: Vec<String>,
    pub quiz_mode: bool,
    pub goal: usize,
    pub goal_day: i64,
    pub plan: Option<Plan>,
    pub offset: i64,
    pub offset_day: i64,
    pub pin: Option<Pin>,
    pub progress: BTreeMap<String, Progress>,
    pub log: BTreeMap<i64, DayLog>,
    /// Cụm của từng cấp đã qua ở phần Luyện tập, để đổi chủ đề thì cấp cũ không đổi.
    pub cleared: Vec<Vec<String>>,
    /// Đã bỏ các cụm chưa học khỏi phần ôn lại, xem `tidy`.
    pub tidied: bool,
    /// Đã chuyển các cụm ở mốc 3 tháng của bản cũ sang chờ mốc 6 tháng, xem `lengthen`.
    pub lengthened: bool,
    /// Từ người học tự thêm, cũ trước mới sau.
    pub own: Vec<Own>,
    /// Bài đọc của ngày và ngày đọc xong từng bài.
    pub reading: Option<(i64, String)>,
    pub reads: BTreeMap<String, i64>,
    /// Các lần đo vốn từ, cũ trước mới sau.
    pub vocab: Vec<Measure>,
    /// Các lần nộp đề, cũ trước mới sau, và bài đang làm dở của từng đề.
    pub exams: Vec<crate::exam::Attempt>,
    pub exam_drafts: BTreeMap<String, serde_json::Value>,
    /// Lộ trình riêng, trống khi người học chưa lập.
    pub path: Option<crate::path::Path>,
    /// Cụm người học tự lưu và cụm hay quên của phần flashcard. Xem `deck`.
    pub saved: crate::deck::Flags,
    pub weak: crate::deck::Flags,
    /// Giờ sửa của từng mục, để gộp với máy khác. Xem `sync`.
    pub sync: crate::sync::Meta,
}

/// Băm FNV-1a rồi trộn, cho kết quả giống nhau ở app và widget.
pub(crate) fn hash(seed: u64, s: &str) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325u64 ^ seed;
    for b in s.bytes() {
        h = (h ^ b as u64).wrapping_mul(0x0100_0000_01b3);
    }
    h ^= h >> 33;
    h = h.wrapping_mul(0xff51_afd7_ed55_8ccd);
    h ^ (h >> 33)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Full,
    Ask,
    Result,
}

#[derive(Debug, Clone)]
pub struct Entry {
    pub slot: i64,
    pub phrase: &'static Phrase,
    pub kind: Kind,
    pub pin: Option<Pin>,
}

impl State {
    pub fn home(&self) -> Look {
        self.home_look.clone().unwrap_or_default()
    }

    pub fn lock(&self) -> Look {
        self.lock_look.clone().unwrap_or_else(Look::lock)
    }

    pub fn pace(&self) -> i64 {
        if PACES.contains(&self.minutes) {
            self.minutes
        } else {
            PACES[0]
        }
    }

    /// Độ dài một lượt, tính bằng giây.
    pub fn span(&self) -> i64 {
        self.pace() * 60
    }

    fn slot(&self, clock: Clock) -> i64 {
        clock.now.div_euclid(self.span())
    }

    pub fn set_look(&mut self, home: Option<Look>, lock: Option<Look>, minutes: Option<i64>) {
        self.home_look = home.map(Look::fixed).or(self.home_look.take());
        self.lock_look = lock.map(Look::fixed).or(self.lock_look.take());
        let before = self.pace();
        self.minutes = minutes.unwrap_or(self.minutes);
        if self.pace() != before {
            // Số thứ tự lượt đổi theo, nên bỏ kết quả đang ghim.
            self.pin = None;
            self.offset = 0;
        }
    }

    pub fn prog(&self, id: &str) -> Progress {
        self.progress.get(id).cloned().unwrap_or_default()
    }

    fn prog_mut(&mut self, id: &str) -> &mut Progress {
        self.progress.entry(id.to_string()).or_default()
    }

    pub(crate) fn in_topics(&self, p: &Phrase) -> bool {
        self.topics.is_empty() || p.topic == OWN || p.topics().any(|t| self.topics.iter().any(|s| s == t))
    }

    /// Nhóm danh mục đang học mà cụm này được tính vào khi chia đều cụm mới.
    pub(crate) fn purpose(&self, p: &Phrase) -> &'static str {
        p.topics().find(|t| self.topics.iter().any(|s| s == t)).map_or(p.group(), phrases::group_of)
    }

    pub fn goal_for(&self, day: i64) -> (usize, bool) {
        if self.goal_day == day && self.goal > 0 {
            return (self.goal, true);
        }
        let kept = self.plan.as_ref().filter(|p| p.day == day && p.goal > 0).map(|p| p.goal);
        match kept.or_else(|| self.daily(day)) {
            Some(n) => (n, true),
            None => (DEFAULT_GOAL, false),
        }
    }

    /// Cụm chưa học có thể đưa vào hôm nay: chưa hiện lần nào, hoặc đã nghỉ đủ ngày.
    pub(crate) fn rested(&self, id: &str, day: i64) -> bool {
        let g = self.prog(id);
        g.shown_day == 0 || g.shown_day >= day || day - g.shown_day >= REST_DAYS
    }

    pub fn is_due(&self, id: &str, day: i64) -> bool {
        let p = self.prog(id);
        p.class > 0 && p.class < LAST_CLASS && p.due_day <= day
    }

    /// Còn phải hỏi hôm nay để lên mốc.
    pub fn still_due(&self, id: &str, day: i64) -> bool {
        self.is_due(id, day) && self.prog(id).done_day != day
    }

    /// Số lần đúng liên tiếp trong ngày.
    pub fn streak(&self, id: &str, day: i64) -> u8 {
        let g = self.prog(id);
        if g.streak_day == day { g.streak } else { 0 }
    }

    /// Câu ví dụ dùng cho cụm này hôm nay. Mỗi lần ôn sang một câu khác, còn trong cùng một ngày thì giữ nguyên.
    pub fn sample_no(&self, id: &str, day: i64) -> usize {
        let g = self.prog(id);
        if g.class == 0 || g.passed_day == day {
            return 0;
        }
        1 + g.reviews as usize - (g.review_day == day && g.reviews > 0) as usize
    }

    /// Widget có được hỏi cụm này không.
    fn askable(&self, id: &str, day: i64) -> bool {
        self.prog(id).done_day != day
    }

    fn build_plan(&self, day: i64) -> Plan {
        let seed = hash(self.seed, &day.to_string());
        let mut order: Vec<String> = Vec::new();

        // Cụm đã thuộc hôm nay đi trước.
        for p in phrases::all() {
            let g = self.prog(p.id);
            if g.class > 0 && g.passed_day == day {
                order.push(p.id.to_string());
            }
        }

        // Từ tự thêm mà chưa học thì luôn được ưu tiên.
        let own = self.own.iter().filter(|o| self.prog(&o.id).class == 0);
        order.extend(own.take(self.own_room(day)).map(|o| o.id.clone()));

        let mut gaps: Vec<&'static Phrase> = self.gaps().into_iter().filter(|p| self.rested(p.id, day)).collect();
        match &self.path {
            Some(path) => self.fill_by_path(path, &mut order, gaps, day, seed),
            None => {
                gaps.reverse();
                self.fill_by_topics(&mut order, gaps, day, seed);
            }
        }
        order.truncate(MAX_GOAL);

        let mut due: Vec<(&String, i64)> =
            self.progress.iter().filter(|(id, _)| self.is_due(id, day)).map(|(id, p)| (id, p.due_day)).collect();
        due.sort_by_key(|(id, d)| (*d, hash(seed, id)));
        let mut old: Vec<String> = due.into_iter().take(OLD_MAX).map(|(id, _)| id.clone()).collect();
        let mut rest: Vec<&String> = self
            .progress
            .iter()
            .filter(|(id, p)| p.class > 0 && p.passed_day != day && !old.contains(id))
            .map(|(id, _)| id)
            .collect();
        rest.sort_by_key(|id| hash(seed, id));
        let missing = OLD_MIN.saturating_sub(old.len());
        old.extend(rest.into_iter().take(missing).cloned());
        Plan { day, order, old, goal: self.daily(day).unwrap_or(0) }
    }

    /// Khi chưa có lộ trình: đã đo vốn từ thì xen một cụm bù từ nền còn thiếu với một cụm của chủ đề, và để cụm hiếm sau cùng.
    fn fill_by_topics(&self, order: &mut Vec<String>, mut gaps: Vec<&'static Phrase>, day: i64, seed: u64) {
        let rank = phrases::level_rank(&self.level);
        let filling = !gaps.is_empty();

        // Rồi tới cụm mới, gần trình độ trước. Cụm vừa hiện trong 7 ngày chỉ dùng khi hết cụm khác.
        for recent in [false, true] {
            let mut groups: BTreeMap<&str, Vec<&Phrase>> = BTreeMap::new();
            for p in phrases::all() {
                let g = self.prog(p.id);
                let is_recent = g.shown_day > 0 && g.shown_day < day && day - g.shown_day < REST_DAYS;
                let taken = order.iter().any(|o| o == p.id);
                if g.class == 0 && self.in_topics(p) && is_recent == recent && !taken {
                    groups.entry(self.purpose(p)).or_default().push(p);
                }
            }
            // Số danh mục có thể nhiều hơn mục tiêu một ngày, nên mỗi ngày bắt đầu từ một danh mục khác.
            let mut groups: Vec<(&str, Vec<&Phrase>)> = groups.into_iter().collect();
            groups.sort_by_key(|(name, _)| (filling && *name == "hard", hash(seed, name)));
            let mut lists: Vec<Vec<&Phrase>> = groups.into_iter().map(|(_, l)| l).collect();
            for l in &mut lists {
                l.sort_by_key(|p| ((phrases::level_rank(p.level) - rank).abs(), hash(seed, p.id)));
                l.reverse();
            }
            while order.len() < MAX_GOAL && lists.iter().any(|l| !l.is_empty()) {
                for l in &mut lists {
                    if let Some(p) = l.pop() {
                        for id in [gaps.pop().map(|g| g.id), Some(p.id)].into_iter().flatten() {
                            if !order.iter().any(|o| o == id) {
                                order.push(id.to_string());
                            }
                        }
                    }
                }
            }
        }
        // Chủ đề đã học hết thì phần còn lại là từ nền.
        for g in gaps.into_iter().rev() {
            if order.len() < MAX_GOAL && !order.iter().any(|o| o == g.id) {
                order.push(g.id.to_string());
            }
        }
    }

    pub fn plan_for(&self, day: i64) -> Plan {
        match &self.plan {
            Some(p) if p.day == day => p.clone(),
            _ => self.build_plan(day),
        }
    }

    /// Lưu bộ từ của ngày ở lần cần đầu tiên, nên cả ngày không đổi.
    pub fn ensure_plan(&mut self, day: i64) {
        if self.plan.as_ref().is_some_and(|p| p.day == day) {
            return;
        }
        self.plan = Some(self.build_plan(day));
        self.mark_shown(day);
    }

    fn mark_shown(&mut self, day: i64) {
        for id in self.new_ids(day) {
            self.prog_mut(&id).shown_day = day;
        }
    }

    pub fn new_ids(&self, day: i64) -> Vec<String> {
        let (goal, _) = self.goal_for(day);
        self.plan_for(day).order.into_iter().take(goal).collect()
    }

    /// Chia bộ từ trong ngày thành cụm đến hạn còn phải hỏi và các cụm khác.
    fn cycle(&self, day: i64) -> (Vec<String>, Vec<String>) {
        let new = self.new_ids(day);
        let old = self.plan_for(day).old;
        let mut all: Vec<String> = Vec::new();
        for i in 0..new.len().max(old.len()) {
            for l in [&new, &old] {
                if let Some(id) = l.get(i) {
                    if !all.contains(id) {
                        all.push(id.clone());
                    }
                }
            }
        }
        if !self.quiz_mode {
            return (Vec::new(), all);
        }
        all.into_iter().partition(|id| self.still_due(id, day))
    }

    /// Các cụm hỏi bằng thông báo vào những thời điểm `times`, xoay vòng bắt đầu sau cụm `last` vừa hỏi.
    pub fn quiz(&self, times: &[i64], last: &str, tz: i64) -> Vec<(i64, i64, &'static Phrase)> {
        let mut last = last.to_string();
        let mut cached: Option<(i64, Vec<String>)> = None;
        let mut out = Vec::new();
        for &at in times {
            let day = day_of(at, tz);
            if cached.as_ref().is_none_or(|c| c.0 != day) {
                let (mut ids, rest) = self.cycle(day);
                ids.extend(rest);
                cached = Some((day, ids));
            }
            let Some((_, ids)) = &cached else { continue };
            let from = ids.iter().position(|id| *id == last).map_or(0, |i| i + 1);
            let found = ids.iter().cycle().skip(from).take(ids.len()).find(|id| self.askable(id, day));
            let Some(phrase) = found.and_then(|id| phrases::get(id)) else { continue };
            last = phrase.id.to_string();
            out.push((at, day, phrase));
        }
        out
    }

    /// Cụm ở lượt `i` trong ngày. Cụm đến hạn chưa đủ 3 lần chiếm ít nhất nửa số lượt.
    fn pick(due: &[String], rest: &[String], i: i64) -> Option<String> {
        let i = i.max(0) as usize;
        let from = |l: &[String], k: usize| l.get(k % l.len().max(1)).cloned();
        if due.is_empty() {
            from(rest, i)
        } else if rest.is_empty() {
            from(due, i)
        } else if i % 2 == 0 {
            from(due, i / 2)
        } else {
            from(rest, i / 2)
        }
    }

    /// Ngày của một lượt 5 phút, và số thứ tự lượt trong ngày đó.
    fn turn(&self, slot: i64, tz: i64) -> (i64, i64) {
        let day = day_of(slot * self.span(), tz);
        let first = (day * 86_400 - tz).div_euclid(self.span());
        let offset = if self.offset_day == day { self.offset } else { 0 };
        (day, slot - first + offset)
    }

    pub fn timeline(&self, clock: Clock, count: i64) -> Vec<Entry> {
        let mut out = Vec::new();
        let mut cached: Option<(i64, Vec<String>, Vec<String>)> = None;
        let now = self.slot(clock);
        for slot in now..now + count {
            let (day, turn) = self.turn(slot, clock.tz);
            if cached.as_ref().is_none_or(|c| c.0 != day) {
                let (due, rest) = self.cycle(day);
                cached = Some((day, due, rest));
            }
            let Some((_, due, rest)) = &cached else { continue };
            let pin = self.pin.as_ref().filter(|p| p.slot == slot);
            let id = pin.map(|p| p.id.clone()).or_else(|| Self::pick(due, rest, turn));
            let Some(phrase) = id.as_deref().and_then(phrases::get) else { continue };
            let kind = if !self.quiz_mode {
                Kind::Full
            } else if pin.is_some() {
                Kind::Result
            } else if self.askable(phrase.id, day) {
                Kind::Ask
            } else {
                Kind::Full
            };
            out.push(Entry { slot, phrase, kind, pin: pin.cloned() });
        }
        out
    }

    pub fn current(&self, clock: Clock) -> Option<Entry> {
        self.timeline(clock, 1).pop()
    }

    /// Lần hỏi này cho nghĩa Việt để chọn cụm tiếng Anh, hay cho cụm để chọn định nghĩa.
    /// Đổi chiều sau mỗi lần đúng, nên đủ 3 lần đúng là đã gặp cả hai chiều.
    pub fn reversed(&self, id: &str, day: i64) -> bool {
        let g = self.prog(id);
        let right = if g.streak_day == day { g.streak as u64 } else { 0 };
        (hash(self.seed ^ 5, id) + right) % 2 == 1
    }

    /// Bốn nghĩa cho widget lớn và hai nghĩa cho Màn hình khóa.
    pub fn options(&self, id: &str, salt: i64) -> (Vec<&'static Phrase>, Vec<&'static Phrase>) {
        let Some(right) = phrases::get(id) else {
            return (vec![], vec![]);
        };
        let seed = hash(self.seed ^ salt as u64, id);
        let mut wrong: Vec<&'static Phrase> =
            phrases::all().iter().filter(|p| p.en != right.en && p.vi != right.vi && (right.topic == OWN || p.group() == right.group())).collect();
        wrong.sort_by_key(|p| (p.kind != right.kind, hash(seed, p.id)));
        let mut seen = std::collections::HashSet::new();
        wrong.retain(|p| seen.insert(p.en));
        wrong.truncate(3);
        let mut two = vec![right];
        two.extend(wrong.first().copied());
        let mut four = vec![right];
        four.extend(wrong);
        two.sort_by_key(|p| hash(seed ^ 7, p.id));
        four.sort_by_key(|p| hash(seed ^ 11, p.id));
        (four, two)
    }

    /// Ghi một lần trả lời. `on_widget` ghim kết quả lên widget tới lần đổi cụm kế tiếp.
    pub fn answer(&mut self, id: &str, choice: &str, clock: Clock, on_widget: bool) -> Option<Pin> {
        let day = clock.day();
        let slot = self.slot(clock);
        if on_widget {
            // Chạm hai lần nhanh thì chỉ tính lần đầu.
            if let Some(p) = self.pin.as_ref().filter(|p| p.slot == slot && p.id == id) {
                return Some(p.clone());
            }
        }
        phrases::get(id)?;
        let due = self.still_due(id, day);
        let mut learned = false;
        let correct = choice == id;
        let g = self.prog_mut(id);
        let first = g.streak_day != day;
        if first {
            g.streak = 0;
            g.streak_day = day;
        }
        g.streak = if correct { (g.streak + 1).min(NEEDED) } else { 0 };
        let missed = !correct && due && g.lapse_day != day;
        if missed {
            g.miss(day);
        }
        let mut advanced = false;
        let mut checked = false;
        if g.streak == NEEDED && g.done_day != day {
            g.done_day = day;
            if due && g.forgotten() {
                g.relearn(day);
                checked = true;
            } else if due && day >= g.full_day {
                // Mới quên thì khoảng chờ này vẫn được chia nhỏ, từ mốc sau mới bớt.
                g.rise(g.class + 1, day);
                g.lapses = g.lapses.saturating_sub(1);
                advanced = true;
                checked = true;
            } else if due {
                // Lần hỏi thêm của cụm hay quên: nhớ được thì chờ tiếp, chưa lên mốc.
                g.plan_check(day);
                checked = true;
            } else if g.class == 0 {
                // Đúng 3 lần liên tiếp trên widget cũng tính là đã học cụm này.
                g.learn(day);
                advanced = true;
                learned = true;
            }
        }
        if checked {
            g.reviews += 1;
            g.review_day = day;
        }
        let pin = Pin { slot, id: id.to_string(), correct, streak: g.streak, advanced };
        if due && (first || missed) {
            let log = self.log.entry(day).or_default();
            log.asked += u32::from(first);
            log.missed += u32::from(missed);
        }
        if learned {
            self.log.entry(day).or_default().passed += 1;
        } else if checked {
            self.log.entry(day).or_default().reviewed += 1;
        }
        if on_widget {
            self.pin = Some(pin.clone());
        }
        Some(pin)
    }

    /// Sang câu tiếp ngay, không đợi 5 phút.
    pub fn next(&mut self, clock: Clock) {
        let day = clock.day();
        let now = self.current(clock).map(|e| e.phrase.id);
        if self.offset_day != day {
            self.offset = 0;
            self.offset_day = day;
        }
        self.pin = None;
        let (due, rest) = self.cycle(day);
        let (_, turn) = self.turn(self.slot(clock), clock.tz);
        let span = 2 * (due.len() + rest.len()).max(1) as i64;
        let step = (1..=span)
            .find(|k| {
                Self::pick(&due, &rest, turn + k)
                    .is_some_and(|id| Some(id.as_str()) != now && (!self.quiz_mode || self.askable(&id, day)))
            })
            .unwrap_or(1);
        self.offset += step;
    }

    pub fn set_goal(&mut self, n: usize, clock: Clock) {
        let day = clock.day();
        self.goal = n.clamp(1, MAX_GOAL);
        self.goal_day = day;
        self.ensure_plan(day);
        // Cụm đã thuộc hôm nay đứng trước, để giảm mục tiêu không làm mất chúng khỏi danh sách.
        let done: Vec<String> =
            self.progress.iter().filter(|(_, g)| g.class > 0 && g.passed_day == day).map(|(id, _)| id.clone()).collect();
        if let Some(p) = &mut self.plan {
            p.order.sort_by_key(|id| !done.contains(id));
        }
        self.mark_shown(day);
    }

    pub fn set_profile(&mut self, level: &str, topics: Vec<String>, clock: Clock) {
        self.level = level.to_string();
        self.topics = topics;
        self.onboarded = true;
        self.plan = None;
        self.pin = None;
        self.ensure_plan(clock.day());
    }

    /// Qua hết các vòng của phần học từ, vòng cuối là phát âm, thì cụm thành "Mới thuộc".
    pub fn pass(&mut self, id: &str, clock: Clock) -> bool {
        let day = clock.day();
        if phrases::get(id).is_none() {
            return false;
        }
        let g = self.prog_mut(id);
        if g.class == 0 {
            g.learn(day);
            self.log.entry(day).or_default().passed += 1;
        }
        true
    }

    /// Bản cũ bắt làm đủ ba bài. Cụm đã đạt phát âm ở bản đó thì nay tính là thuộc.
    pub fn migrate(&mut self, clock: Clock) {
        let ids: Vec<String> =
            self.progress.iter().filter(|(_, g)| g.class == 0 && g.steps[1]).map(|(id, _)| id.clone()).collect();
        for id in ids {
            self.pass(&id, clock);
        }
    }

    /// Chạy một lần. Nút thử cũ trong Cài đặt coi 10 cụm chưa học là đã thuộc, làm chúng nằm trong phần ôn lại.
    /// Cụm học thật luôn có ghi trong nhật ký của ngày đó, còn cụm từ nút thử thì không. Cụm đã trả lời đúng
    /// 3 lần trên widget thì vẫn giữ, và cụm mới đúng đủ 3 lần ở bản cũ nay được tính là đã học.
    pub fn tidy(&mut self) -> bool {
        if self.tidied {
            return false;
        }
        self.tidied = true;
        let log = &self.log;
        for g in self.progress.values_mut() {
            if g.class == 1 && log.get(&g.passed_day).is_none_or(|l| l.passed == 0) {
                *g = Progress { shown_day: g.shown_day, ..Default::default() };
            }
        }
        for g in self.progress.values_mut().filter(|g| g.class == 0 && g.done_day > 0) {
            let day = g.done_day;
            g.learn(day);
            self.log.entry(day).or_default().passed += 1;
        }
        let progress = &self.progress;
        if let Some(p) = &mut self.plan {
            p.old.retain(|id| progress.get(id).is_some_and(|g| g.class > 0));
        }
        true
    }

    /// Chạy một lần. Bản cũ dừng ở mốc 3 tháng, nên các cụm đã tới đó nay chờ mốc 6 tháng.
    pub fn lengthen(&mut self) -> bool {
        if self.lengthened {
            return false;
        }
        self.lengthened = true;
        for g in self.progress.values_mut().filter(|g| g.class == 5) {
            g.rise(5, g.due_day.max(g.done_day));
        }
        true
    }

    /// Đưa một cụm lên đầu các cụm chưa học của hôm nay. Mục tiêu đã đủ thì ngày hôm nay học thêm một cụm.
    pub fn promote(&mut self, id: &str, clock: Clock) -> bool {
        let day = clock.day();
        if phrases::get(id).is_none() || self.prog(id).class > 0 {
            return false;
        }
        self.ensure_plan(day);
        let progress = &self.progress;
        let mut at = 0;
        if let Some(p) = &mut self.plan {
            p.order.retain(|x| x != id);
            let done = |x: &String| progress.get(x).is_some_and(|g| g.class > 0);
            // Cụm đã học hôm nay đứng trước, để không bị đẩy khỏi danh sách.
            p.order.sort_by_key(|x| !done(x));
            at = p.order.iter().take_while(|x| done(*x)).count();
            p.order.insert(at, id.to_string());
        }
        let (goal, _) = self.goal_for(day);
        if at >= goal {
            self.goal = at + 1;
            self.goal_day = day;
        }
        self.mark_shown(day);
        true
    }

    /// Thêm hoặc sửa một từ của người học. Từ mới được học ngay trong ngày.
    pub fn save_own(&mut self, own: Own, clock: Clock) {
        phrases::register(&own);
        let id = own.id.clone();
        match self.own.iter_mut().find(|o| o.id == id) {
            Some(o) => *o = own,
            None => {
                self.own.push(own);
                self.promote(&id, clock);
            }
        }
    }

    pub fn remove_own(&mut self, id: &str) -> bool {
        let before = self.own.len();
        self.own.retain(|o| o.id != id);
        if self.own.len() == before {
            return false;
        }
        self.progress.remove(id);
        self.saved.remove(id);
        self.weak.remove(id);
        if let Some(p) = &mut self.plan {
            p.order.retain(|x| x != id);
            p.old.retain(|x| x != id);
        }
        if self.pin.as_ref().is_some_and(|p| p.id == id) {
            self.pin = None;
        }
        true
    }

    /// Chỉ dùng khi chụp ảnh kiểm tra: coi 10 cụm là đã thuộc và đến hạn hôm nay.
    pub fn demo(&mut self, clock: Clock) {
        let day = clock.day();
        self.ensure_plan(day);
        let order = self.plan_for(day).order;
        let mut ids: Vec<&'static str> = phrases::all()
            .iter()
            .filter(|p| self.in_topics(p) && self.prog(p.id).class == 0 && !order.iter().any(|t| t == p.id))
            .map(|p| p.id)
            .collect();
        ids.sort_by_key(|id| hash(self.seed ^ 99, id));
        for id in ids.into_iter().take(10) {
            let g = self.prog_mut(id);
            g.class = 1;
            g.passed_day = day - 3;
            g.due_day = day;
        }
        self.plan = Some(Plan { order, ..self.build_plan(day) });
        self.pin = None;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const DAY0: i64 = 20_000 * 86_400;
    const TZ: i64 = 25_200;

    /// `secs` giây sau nửa đêm giờ Việt Nam của ngày thứ `day`.
    fn at(day: i64, secs: i64) -> Clock {
        Clock { now: DAY0 + day * 86_400 + secs - TZ, tz: TZ }
    }

    fn fresh() -> State {
        let mut s = State { seed: 42, ..Default::default() };
        let topics = ["vstep", "kid_daily", "kid_play"].map(String::from).to_vec();
        s.set_profile("B1", topics, at(0, 0));
        s
    }

    fn learn(s: &mut State, id: &str, c: Clock) {
        assert!(s.pass(id, c));
    }

    #[test]
    fn default_day_has_ten_new_and_is_stable() {
        let mut s = fresh();
        let ids = s.new_ids(at(0, 3600).day());
        assert_eq!(ids.len(), 10);
        let kids = ids.iter().filter(|i| s.purpose(phrases::get(i).unwrap()) == "kid").count();
        assert_eq!(kids, 5, "chia đều hai mục đích");
        s.ensure_plan(at(0, 80_000).day());
        assert_eq!(ids, s.new_ids(at(0, 80_000).day()));
    }

    #[test]
    fn a_phrase_can_belong_to_many_topics() {
        let p = phrases::all().iter().find(|p| p.text == "mental health").unwrap();
        for t in ["ielts", "med", "psy", "vstep"] {
            let mut s = fresh();
            s.topics = vec![t.into()];
            assert!(s.in_topics(p), "{t}");
            assert_eq!(s.purpose(p), t);
        }
        let mut s = fresh();
        s.topics = vec!["toeic".into()];
        assert!(!s.in_topics(p));
    }

    #[test]
    fn every_topic_gets_its_turn() {
        let all = ["vstep", "ielts", "toeic", "hard", "edu", "med", "tech", "psy", "pol", "life", "work", "young", "kid_daily"];
        for t in all {
            assert!(phrases::all().iter().filter(|p| p.topics().any(|x| x == t)).count() >= 15, "{t}");
        }
        let mut s = State { seed: 42, ..Default::default() };
        s.set_profile("B1", all.map(String::from).to_vec(), at(0, 0));
        let mut seen = std::collections::BTreeSet::new();
        for d in 0..7 {
            s.ensure_plan(at(d, 0).day());
            seen.extend(s.new_ids(at(d, 0).day()).iter().map(|i| s.purpose(phrases::get(i).unwrap())));
        }
        assert_eq!(seen.len(), all.len());
    }

    #[test]
    fn changing_goal_keeps_the_first_phrases() {
        let mut s = fresh();
        let day = at(0, 0).day();
        let before = s.new_ids(day);
        s.set_goal(5, at(0, 100));
        assert_eq!(s.new_ids(day), before[..5].to_vec());
        s.set_goal(15, at(0, 200));
        let after = s.new_ids(day);
        assert_eq!(after.len(), 15);
        assert_eq!(after[..10].to_vec(), before);
    }

    #[test]
    fn goal_only_lasts_one_day_and_new_phrases_change() {
        let mut s = fresh();
        s.set_goal(3, at(0, 0));
        let first = s.new_ids(at(0, 0).day());
        s.ensure_plan(at(1, 0).day());
        let second = s.new_ids(at(1, 0).day());
        assert_eq!(second.len(), 10);
        assert!(first.iter().all(|id| !second.contains(id)));
    }

    #[test]
    fn timeline_changes_every_five_minutes_and_crosses_midnight() {
        let s = fresh();
        let t = s.timeline(at(0, 86_400 - 900), 12);
        assert_eq!(t.len(), 12);
        for w in t.windows(2) {
            assert_eq!(w[1].slot - w[0].slot, 1);
            assert_ne!(w[0].phrase.id, w[1].phrase.id);
        }
        let tomorrow = s.new_ids(at(1, 0).day());
        assert!(tomorrow.iter().any(|i| i == t[3].phrase.id));
    }

    #[test]
    fn pace_can_be_changed() {
        let mut s = fresh();
        assert_eq!(s.pace(), 5);
        for m in PACES {
            s.set_look(None, None, Some(m));
            let t = s.timeline(at(0, 0), 30);
            assert_eq!(t.len(), 30);
            assert_eq!(s.current(at(0, m * 60 - 1)).unwrap().phrase.id, t[0].phrase.id);
            assert_eq!(s.current(at(0, m * 60)).unwrap().phrase.id, t[1].phrase.id);
            assert_ne!(t[0].phrase.id, t[1].phrase.id);
        }
        s.set_look(None, None, Some(7));
        assert_eq!(s.pace(), 5);
    }

    #[test]
    fn look_always_keeps_the_phrase_or_its_meaning() {
        let mut s = fresh();
        assert!(!s.lock().ipa && s.home().ipa);
        s.set_look(Some(Look { phrase: false, meaning: false, ..Look::default() }), None, None);
        assert!(s.home().phrase);
        s.set_look(None, Some(Look { phrase: false, ..Look::default() }), None);
        assert!(!s.lock().phrase && s.lock().meaning);
        assert!(s.home().phrase, "đổi màn hình khóa không đụng màn hình chính");
    }

    #[test]
    fn full_mode_never_asks_and_repeats_twenty_phrases() {
        let mut s = fresh();
        s.demo(at(0, 0));
        assert!(s.timeline(at(0, 0), 288).iter().all(|e| e.kind == Kind::Full));
        let mut ids: Vec<_> = s.timeline(at(0, 0), 20).iter().map(|e| e.phrase.id).collect();
        ids.sort();
        ids.dedup();
        assert_eq!(ids.len(), 20);
    }

    #[test]
    fn quiz_mode_asks_every_phrase() {
        let mut s = fresh();
        s.quiz_mode = true;
        assert!(s.timeline(at(0, 0), 50).iter().all(|e| e.kind == Kind::Ask));
        s.demo(at(0, 0));
        assert!(s.timeline(at(0, 0), 50).iter().all(|e| e.kind == Kind::Ask));
    }

    #[test]
    fn three_right_answers_make_a_new_phrase_learned() {
        let mut s = fresh();
        s.quiz_mode = true;
        let id = s.current(at(0, 0)).unwrap().phrase.id;
        for k in 0..3 {
            assert_eq!(s.prog(id).class, 0);
            assert_eq!(s.answer(id, id, at(0, k * 300), true).unwrap().advanced, k == 2);
        }
        assert_eq!(s.prog(id).class, 1);
        assert_eq!(s.log[&at(0, 0).day()].passed, 1);
        assert!(!s.is_due(id, at(2, 0).day()) && s.is_due(id, at(3, 0).day()));
        assert!(s.timeline(at(0, 1200), 60).iter().filter(|e| e.phrase.id == id).all(|e| e.kind == Kind::Full));
    }

    #[test]
    fn three_in_a_row_moves_to_the_next_class() {
        let mut s = fresh();
        s.quiz_mode = true;
        s.demo(at(0, 0));
        let id = s.current(at(0, 0)).unwrap().phrase.id;
        let r = s.answer(id, id, at(0, 0), true).unwrap();
        assert!(r.correct && r.streak == 1 && !r.advanced);
        assert_eq!(s.current(at(0, 60)).unwrap().kind, Kind::Result);
        // Chạm lại trong cùng lượt không tính thêm.
        assert_eq!(s.answer(id, id, at(0, 60), true).unwrap().streak, 1);
        assert_eq!(s.answer(id, "x", at(0, 600), true).unwrap().streak, 0);
        for k in 1..=3 {
            let r = s.answer(id, id, at(0, 600 + k * 300), true).unwrap();
            assert_eq!(r.streak, k as u8);
            assert!(!r.advanced, "hôm nay có một lần sai nên chưa lên mốc");
        }
        assert_eq!((s.prog(id).class, s.prog(id).due_day), (1, at(1, 0).day()));
        // Hết ngày hôm đó không hỏi lại cụm này.
        assert!(s.timeline(at(0, 3000), 200).iter().filter(|e| e.phrase.id == id).all(|e| e.kind != Kind::Ask));
    }

    #[test]
    fn streak_restarts_the_next_day_without_losing_class() {
        let mut s = fresh();
        s.demo(at(0, 0));
        let id = s.plan_for(at(0, 0).day()).old[0].clone();
        s.answer(&id, &id, at(0, 0), false);
        s.answer(&id, &id, at(0, 10), false);
        assert_eq!(s.answer(&id, &id, at(1, 0), false).unwrap().streak, 1);
        assert_eq!(s.prog(&id).class, 1);
        assert!(s.is_due(&id, at(1, 0).day()));
    }

    #[test]
    fn next_goes_to_another_question() {
        let mut s = fresh();
        s.quiz_mode = true;
        s.demo(at(0, 0));
        let c = at(0, 0);
        for _ in 0..12 {
            let e = s.current(c).unwrap();
            s.answer(e.phrase.id, e.phrase.id, c, true);
            assert_eq!(s.current(c).unwrap().kind, Kind::Result);
            s.next(c);
            let n = s.current(c).unwrap();
            assert_ne!(n.phrase.id, e.phrase.id);
            assert_eq!(n.kind, Kind::Ask);
        }
    }

    #[test]
    fn passing_pronunciation_sets_the_first_milestone() {
        let mut s = fresh();
        let c = at(0, 0);
        let id = s.new_ids(c.day())[0].clone();
        learn(&mut s, &id, c);
        assert_eq!(s.prog(&id).class, 1);
        assert_eq!(s.log[&c.day()].passed, 1);
        assert!(!s.is_due(&id, c.day() + 2));
        assert!(s.is_due(&id, c.day() + 3));
        assert!(s.new_ids(c.day()).contains(&id), "cụm vừa thuộc vẫn nằm trong ngày");
    }

    #[test]
    fn practice_before_the_milestone_does_not_advance() {
        let mut s = fresh();
        let c = at(0, 0);
        let id = s.new_ids(c.day())[0].clone();
        learn(&mut s, &id, c);
        for _ in 0..3 {
            assert!(!s.answer(&id, &id, c, false).unwrap().advanced);
        }
        assert_eq!(s.prog(&id).class, 1);
    }

    #[test]
    fn milestones_are_3_7_30_90_180_365_days() {
        let mut s = fresh();
        let c = at(0, 0);
        let id = s.new_ids(c.day())[0].clone();
        learn(&mut s, &id, c);
        for (d, class) in [(3, 2), (7, 3), (30, 4), (90, 5), (180, 6), (365, 7)] {
            assert!(!s.is_due(&id, at(d - 1, 0).day()));
            for _ in 0..3 {
                s.answer(&id, &id, at(d, 0), false);
            }
            assert_eq!(s.prog(&id).class, class);
        }
        assert!(!s.is_due(&id, at(900, 0).day()));
    }

    fn three(s: &mut State, id: &str, c: Clock) -> bool {
        (0..3).map(|_| s.answer(id, id, c, false).unwrap().advanced).last().unwrap()
    }

    /// Một cụm đang chờ mốc kế tiếp của `class`, đến hạn đúng ngày 0.
    fn waiting(class: u8) -> State {
        let mut s = fresh();
        let day = at(0, 0).day();
        s.progress.insert("v02".into(), Progress { class, passed_day: day - 400, due_day: day, full_day: day, ..Default::default() });
        s
    }

    #[test]
    fn a_forgotten_phrase_steps_back_and_returns_within_three_days() {
        for (class, back, wait) in [(1, 1, 1), (2, 1, 1), (3, 2, 2), (4, 3, 3), (5, 4, 3), (6, 5, 3)] {
            let mut s = waiting(class);
            s.answer("v02", "x", at(0, 0), false);
            assert!(s.still_due("v02", at(0, 0).day()), "vẫn phải ôn xong trong ngày");
            assert!(!three(&mut s, "v02", at(0, 1)));
            assert_eq!((s.prog("v02").class, s.prog("v02").due_day), (back, at(wait, 0).day()), "mốc {class}");
            assert!(three(&mut s, "v02", at(wait, 0)), "nhớ lại được thì lên lại");
            let gap = GAPS[back as usize + 1];
            assert_eq!((s.prog("v02").class, s.prog("v02").due_day), (back + 1, at(wait + gap / 2, 0).day()));
        }
    }

    #[test]
    fn one_lapse_steps_back_only_once_until_relearned() {
        let mut s = waiting(4);
        s.answer("v02", "x", at(0, 0), false);
        s.answer("v02", "x", at(0, 1), false);
        s.answer("v02", "x", at(1, 0), false);
        assert_eq!((s.prog("v02").class, s.prog("v02").falls), (3, 1));
        // Bỏ dở rồi hôm sau mới ôn xong thì vẫn phải qua lần hỏi lại, chưa lên mốc ngay.
        assert!(!three(&mut s, "v02", at(2, 0)));
        assert_eq!(s.prog("v02").due_day, at(5, 0).day());
        s.answer("v02", "x", at(5, 0), false);
        assert_eq!((s.prog("v02").class, s.prog("v02").falls), (2, 2), "quên lần nữa thì lùi tiếp");
    }

    #[test]
    fn a_phrase_forgotten_once_gets_back_to_the_usual_waits() {
        let mut s = waiting(2);
        s.answer("v02", "x", at(0, 0), false);
        three(&mut s, "v02", at(0, 1));
        assert!(three(&mut s, "v02", at(1, 0)));
        assert_eq!((s.prog("v02").class, s.prog("v02").due_day), (2, at(3, 0).day()));
        assert!(!three(&mut s, "v02", at(3, 0)), "lần hỏi thêm chưa lên mốc");
        assert!(three(&mut s, "v02", at(5, 0)));
        assert_eq!((s.prog("v02").class, s.prog("v02").lapses, s.prog("v02").due_day), (3, 0, at(28, 0).day()));
    }

    #[test]
    fn each_review_uses_another_example() {
        let mut s = fresh();
        let id = s.new_ids(at(0, 0).day())[0].clone();
        assert_eq!(s.sample_no(&id, at(0, 0).day()), 0);
        learn(&mut s, &id, at(0, 0));
        assert_eq!(s.sample_no(&id, at(0, 0).day()), 0, "trong ngày không đổi câu");
        for (n, d) in [3, 7, 30, 90].into_iter().enumerate() {
            assert_eq!(s.sample_no(&id, at(d, 0).day()), n + 1);
            three(&mut s, &id, at(d, 0));
            assert_eq!(s.sample_no(&id, at(d, 0).day()), n + 1);
        }
    }

    #[test]
    fn three_month_phrases_of_the_old_version_wait_for_six_months() {
        let mut s = fresh();
        let day = at(0, 0).day();
        s.progress.insert("v01".into(), Progress { class: 5, passed_day: day - 90, due_day: day, done_day: day, ..Default::default() });
        s.progress.insert("v02".into(), Progress { class: 2, passed_day: day - 3, due_day: day + 4, ..Default::default() });
        assert!(s.lengthen());
        assert_eq!((s.prog("v01").class, s.prog("v01").due_day), (5, day + 90));
        assert_eq!(s.prog("v02").due_day, day + 4);
        assert!(!s.lengthen());
        assert!(three(&mut s, "v02", at(4, 0)), "cụm chưa có full_day vẫn lên mốc");
    }

    fn own(id: &str) -> Own {
        let sample = phrases::OwnSample { en: "We went stargazing last night.".into(), vi: "Tối qua chúng tôi đi ngắm sao.".into(), ipa: String::new() };
        Own { id: id.into(), kind: "v".into(), text: "go stargazing".into(), vi: "đi ngắm sao".into(), en: "to look at the stars".into(), samples: vec![sample], ..Default::default() }
    }

    #[test]
    fn own_words_come_first_today_and_until_learned() {
        let mut s = fresh();
        let c = at(0, 0);
        s.set_goal(3, c);
        let first = s.new_ids(c.day())[0].clone();
        learn(&mut s, &first, c);
        s.save_own(own("u-a"), c);
        assert_eq!(s.new_ids(c.day())[..2], [first.clone(), "u-a".to_string()]);
        assert_eq!(s.new_ids(c.day()).len(), 3);
        s.ensure_plan(at(1, 0).day());
        assert_eq!(s.new_ids(at(1, 0).day())[0], "u-a");
        let (four, two) = s.options("u-a", 1);
        assert_eq!((four.len(), two.len()), (4, 2));
        assert_eq!(s.drill_json(&["u-a"], 1, 0)["rounds"].as_array().unwrap().len(), 3, "thiếu phiên âm thì không có vòng đọc");
        assert!(s.timeline(at(1, 0), 30).iter().any(|e| e.phrase.id == "u-a"));
        learn(&mut s, "u-a", at(1, 0));
        assert!(s.is_due("u-a", at(4, 0).day()));
        assert!(s.remove_own("u-a") && !s.progress.contains_key("u-a"));
        assert!(!s.new_ids(at(1, 0).day()).contains(&"u-a".to_string()));
    }

    #[test]
    fn a_full_day_grows_for_an_own_word() {
        let mut s = fresh();
        let c = at(0, 0);
        s.set_goal(3, c);
        for id in s.new_ids(c.day()) {
            learn(&mut s, &id, c);
        }
        s.save_own(own("u-b"), c);
        assert_eq!(s.new_ids(c.day()).len(), 4);
        assert_eq!(s.new_ids(c.day())[3], "u-b");
    }

    #[test]
    fn options_contain_the_answer_once() {
        let s = fresh();
        for p in phrases::all() {
            let (four, two) = s.options(p.id, 5);
            assert_eq!(four.len(), 4);
            assert_eq!(two.len(), 2);
            assert_eq!(four.iter().map(|o| o.en).collect::<std::collections::HashSet<_>>().len(), 4);
            assert_eq!(four.iter().filter(|o| o.id == p.id).count(), 1);
            assert_eq!(two.iter().filter(|o| o.id == p.id).count(), 1);
        }
    }

    #[test]
    fn unlearned_phrases_leave_the_review_list_once() {
        let mut s = fresh();
        let c = at(5, 0);
        let real = s.new_ids(at(2, 0).day())[0].clone();
        learn(&mut s, &real, at(2, 0));
        s.demo(c);
        let fake = s.plan_for(c.day()).old.into_iter().find(|id| *id != real && id != "v03").unwrap();
        // Một cụm từ nút thử nhưng đã trả lời đúng 3 lần thì giữ.
        let earned = s.plan_for(c.day()).old.into_iter().find(|id| *id != real && *id != fake && id != "v03").unwrap();
        for _ in 0..3 {
            s.answer(&earned, &earned, c, false);
        }
        s.progress.insert("v03".into(), Progress { done_day: at(4, 0).day(), ..Default::default() });
        assert!(s.is_due(&real, c.day()) && s.is_due(&fake, c.day()));
        // Nút thử ghi ngày thuộc lùi 3 ngày, nên chuyển cụm học thật sang ngày khác để tách hai loại.
        s.log.remove(&at(2, 0).day());
        s.progress.get_mut(&real).unwrap().passed_day = at(1, 0).day();
        s.log.entry(at(1, 0).day()).or_default().passed = 1;
        assert!(s.tidy());
        assert!(s.is_due(&real, c.day()), "cụm học thật vẫn ở phần ôn lại");
        assert_eq!(s.prog(&fake).class, 0);
        assert_eq!(s.prog(&earned).class, 2);
        assert_eq!(s.prog("v03").class, 1);
        assert!(!s.plan_for(c.day()).old.contains(&fake));
        assert!(!s.tidy());
    }

    #[test]
    fn lowering_the_goal_keeps_learned_phrases() {
        let mut s = fresh();
        let c = at(0, 0);
        s.set_goal(5, c);
        let last = s.new_ids(c.day())[4].clone();
        learn(&mut s, &last, c);
        s.set_goal(3, c);
        assert_eq!(s.new_ids(c.day()).len(), 3);
        assert!(s.new_ids(c.day()).contains(&last));
    }

    #[test]
    fn widget_questions_use_both_directions() {
        let mut s = fresh();
        let id = s.new_ids(at(0, 0).day())[0].clone();
        let first = s.reversed(&id, at(0, 0).day());
        s.answer(&id, &id, at(0, 0), true);
        assert_ne!(s.reversed(&id, at(0, 0).day()), first);
        let ids = s.new_ids(at(0, 0).day());
        assert!(ids.iter().any(|i| s.reversed(i, 1)) && ids.iter().any(|i| !s.reversed(i, 1)));
    }

    #[test]
    fn old_progress_is_kept() {
        let mut s = fresh();
        let c = at(0, 0);
        s.progress.entry("v01".into()).or_default().steps = [true, true, false];
        s.progress.entry("v02".into()).or_default().steps = [true, false, true];
        s.migrate(c);
        assert_eq!(s.prog("v01").class, 1);
        assert_eq!(s.prog("v02").class, 0);
    }
}
