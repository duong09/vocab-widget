//! Bộ thẻ flashcard: cụm người học tự lưu và cụm bấm "Chưa nhớ".
//! Flashcard chỉ để luyện thêm, nên không hàm nào ở đây đụng tới tiến độ hay lịch ôn.

use crate::engine::{hash, Clock, State};
use crate::phrases::{self, level_rank, Phrase};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

/// Số thẻ nhiều nhất trong một lượt.
const MOST: usize = 20;
/// Số thẻ ít nhất của một lượt đố hình. Bộ có ít tranh hơn thì lấy thêm cụm có tranh ở ngoài bộ.
const PICTURED: usize = 10;
/// Các bộ thẻ, theo thứ tự hiện trên màn hình.
const DECKS: [&str; 4] = ["today", "due", "weak", "saved"];

/// Một dấu bật tắt kèm giờ đổi. Giữ cả dấu đã tắt, để máy khác không làm nó bật lại.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(default)]
pub struct Flag {
    pub at: i64,
    pub on: bool,
}

pub type Flags = BTreeMap<String, Flag>;

fn set(flags: &mut Flags, id: &str, on: bool, now: i64) {
    let old = flags.get(id).copied().unwrap_or_default();
    if old.on != on {
        flags.insert(id.into(), Flag { at: now.max(old.at + 1), on });
    }
}

/// Lần đổi gần nhất thắng, nên gộp theo thứ tự nào cũng ra một kết quả.
pub fn join(into: &mut Flags, other: &Flags) {
    for (id, theirs) in other {
        let mine = into.entry(id.clone()).or_insert(*theirs);
        *mine = (*mine).max(*theirs);
    }
}

/// Chuyển dấu của một từ đã xóa sang từ còn giữ, hoặc bỏ hẳn khi không còn từ nào.
pub fn rename(flags: &mut Flags, gone: &str, keep: Option<&str>) {
    let Some(flag) = flags.remove(gone) else { return };
    if let Some(id) = keep {
        join(flags, &Flags::from([(id.to_string(), flag)]));
    }
}

fn on(flags: &Flags) -> Vec<String> {
    flags.iter().filter(|(_, f)| f.on).map(|(id, _)| id.clone()).collect()
}

impl State {
    pub fn is_saved(&self, id: &str) -> bool {
        self.saved.get(id).is_some_and(|f| f.on)
    }

    pub fn weak_count(&self) -> usize {
        on(&self.weak).len()
    }

    /// Lưu vào hoặc bỏ khỏi "Bộ của tôi".
    pub fn keep(&mut self, id: &str, saved: bool, clock: Clock) -> bool {
        if phrases::get(id).is_none() {
            return false;
        }
        set(&mut self.saved, id, saved, clock.now);
        true
    }

    /// "Đã nhớ" thì ra khỏi bộ hay quên, "Chưa nhớ" thì vào.
    pub fn remember(&mut self, id: &str, known: bool, clock: Clock) -> bool {
        if phrases::get(id).is_none() {
            return false;
        }
        set(&mut self.weak, id, !known, clock.now);
        true
    }

    fn deck(&self, name: &str, day: i64) -> Vec<&'static Phrase> {
        let ids = match name {
            "today" => self.new_ids(day),
            "due" => self.progress.keys().filter(|id| self.still_due(id, day)).cloned().collect(),
            "weak" => on(&self.weak),
            "saved" => on(&self.saved),
            _ => vec![],
        };
        ids.iter().filter_map(|id| phrases::get(id)).collect()
    }

    /// Cụm của một lượt. `drawn` là các cụm có tranh: có danh sách này thì mọi thẻ đều có tranh.
    /// Thiếu thì lấy thêm từ các bộ khác, rồi cụm đã học, rồi cụm đúng chủ đề và gần trình độ nhất. Bộ trống thì vẫn trống.
    fn hand(&self, name: &str, drawn: Option<&BTreeSet<&str>>, seed: u64, day: i64) -> Vec<&'static Phrase> {
        let mut list = self.deck(name, day);
        list.sort_by_key(|p| hash(seed, p.id));
        let Some(drawn) = drawn.filter(|_| !list.is_empty()) else {
            list.truncate(MOST);
            return list;
        };
        list.retain(|p| drawn.contains(p.id));
        if list.len() < PICTURED {
            let level = level_rank(&self.level);
            let mut rest: Vec<&'static Phrase> = phrases::all().iter().collect();
            rest.sort_by_cached_key(|p| {
                (self.prog(p.id).class == 0, !self.in_topics(p), (level_rank(p.level) - level).abs(), hash(seed, p.id))
            });
            for p in DECKS.iter().flat_map(|d| self.deck(d, day)).chain(rest) {
                if list.len() == PICTURED {
                    break;
                }
                if drawn.contains(p.id) && list.iter().all(|o| o.id != p.id) {
                    list.push(p);
                }
            }
        }
        list.truncate(MOST);
        list
    }

    /// `count` là số cụm của bộ, `drawn` là số cụm trong đó có tranh, `quiz` là số thẻ của một lượt đố hình.
    pub fn decks_json(&self, drawn: &BTreeSet<&str>, day: i64) -> Value {
        let list: Value = DECKS
            .iter()
            .map(|name| {
                let all = self.deck(name, day);
                let pictured = all.iter().filter(|p| drawn.contains(p.id)).count();
                json!({"id": name, "count": all.len(), "drawn": pictured, "quiz": self.hand(name, Some(drawn), 0, day).len()})
            })
            .collect();
        json!({"decks": list, "most": MOST})
    }

    /// Các thẻ của một lượt. Mỗi thẻ có sẵn bốn đáp án dễ nhầm và một câu đục lỗ cho cụm chưa có tranh.
    pub fn flash_json(&self, name: &str, drawn: Option<&BTreeSet<&str>>, salt: u64, day: i64) -> Value {
        let seed = hash(self.seed ^ salt, name);
        let cards: Value = self
            .hand(name, drawn, seed, day)
            .into_iter()
            .map(|p| json!({"card": crate::card(p, self, day), "round": self.round("choose", p, &[], self.sample_no(p.id, day), seed)}))
            .collect();
        json!({"cards": cards})
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(now: i64) -> Clock {
        Clock { now, tz: 0 }
    }

    #[test]
    fn marking_cards_never_touches_progress() {
        let mut s = State { seed: 7, ..Default::default() };
        s.set_profile("B1", vec![], at(1_800_000_000));
        let before = s.progress.clone();
        let id = s.new_ids(at(1_800_000_000).day())[0].clone();
        assert!(s.remember(&id, false, at(1_800_000_001)) && s.keep(&id, true, at(1_800_000_002)));
        assert_eq!((s.weak_count(), s.is_saved(&id)), (1, true));
        assert!(s.remember(&id, true, at(1_800_000_003)));
        assert_eq!((s.weak_count(), s.is_saved(&id)), (0, true));
        assert_eq!(s.progress, before);
        assert!(!s.keep("zz", true, at(1_800_000_004)));
    }

    #[test]
    fn a_session_has_every_card_once_and_never_too_many() {
        let mut s = State { seed: 7, ..Default::default() };
        for p in phrases::all().iter().take(30) {
            s.keep(p.id, true, at(5));
        }
        let v = s.flash_json("saved", None, 1, 0);
        let mut ids: Vec<&str> = v["cards"].as_array().unwrap().iter().map(|c| c["card"]["id"].as_str().unwrap()).collect();
        ids.sort_unstable();
        ids.dedup();
        assert_eq!(ids.len(), MOST);
        assert_eq!(s.decks_json(&BTreeSet::new(), 0)["decks"][3]["count"], 30);
    }

    #[test]
    fn a_picture_quiz_only_has_cards_with_pictures() {
        let clock = at(1_800_000_000);
        let mut s = State { seed: 7, ..Default::default() };
        s.set_profile("C1", vec!["acad".into()], clock);
        let new = s.new_ids(clock.day());
        // Trong bộ hôm nay chỉ một cụm có tranh, ngoài bộ thì nhiều.
        let mut drawn: BTreeSet<&str> = phrases::all().iter().map(|p| p.id).filter(|id| !new.iter().any(|n| n == id)).take(300).collect();
        drawn.insert(&new[0]);
        let ids = |name: &str, drawn: &BTreeSet<&str>| -> Vec<&str> { s.hand(name, Some(drawn), 3, clock.day()).iter().map(|p| p.id).collect() };
        let hand = ids("today", &drawn);
        assert_eq!((hand[0], hand.len()), (new[0].as_str(), PICTURED));
        assert!(hand.iter().all(|id| drawn.contains(id)));
        assert_eq!(hand.iter().collect::<BTreeSet<_>>().len(), PICTURED, "không thẻ nào lặp lại");
        assert!(ids("saved", &drawn).is_empty(), "bộ trống không tự có thẻ");
        assert_eq!(ids("today", &BTreeSet::from([new[1].as_str()])), [new[1].as_str()], "hết tranh thì ra ít thẻ hơn");
        let deck = &s.decks_json(&drawn, clock.day())["decks"][0];
        assert_eq!((&deck["drawn"], &deck["quiz"]), (&json!(1), &json!(PICTURED)));
    }

    #[test]
    fn the_later_change_wins_in_any_order() {
        let (mut a, mut b) = (Flags::new(), Flags::new());
        set(&mut a, "x", true, 10);
        set(&mut b, "x", true, 5);
        set(&mut b, "x", false, 20);
        let (mut ab, mut ba) = (a.clone(), b.clone());
        join(&mut ab, &b);
        join(&mut ba, &a);
        assert_eq!(ab, ba);
        assert!(!ab["x"].on);
    }
}
