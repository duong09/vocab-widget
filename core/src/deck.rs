//! Bộ thẻ flashcard: cụm người học tự lưu và cụm bấm "Chưa nhớ".
//! Flashcard chỉ để luyện thêm, nên không hàm nào ở đây đụng tới tiến độ hay lịch ôn.

use crate::engine::{hash, Clock, State};
use crate::phrases::{self, Phrase};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::BTreeMap;

/// Số thẻ nhiều nhất trong một lượt.
const MOST: usize = 20;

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

    pub fn decks_json(&self, day: i64) -> Value {
        let list: Value =
            ["today", "due", "weak", "saved"].iter().map(|name| json!({"id": name, "count": self.deck(name, day).len()})).collect();
        json!({"decks": list, "most": MOST})
    }

    /// Các thẻ của một lượt. Mỗi thẻ có sẵn bốn đáp án dễ nhầm và một câu đục lỗ cho cụm chưa có tranh.
    pub fn flash_json(&self, name: &str, salt: u64, day: i64) -> Value {
        let seed = hash(self.seed ^ salt, name);
        let mut list = self.deck(name, day);
        list.sort_by_key(|p| hash(seed, p.id));
        let cards: Value = list
            .into_iter()
            .take(MOST)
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
        let v = s.flash_json("saved", 1, 0);
        let mut ids: Vec<&str> = v["cards"].as_array().unwrap().iter().map(|c| c["card"]["id"].as_str().unwrap()).collect();
        ids.sort_unstable();
        ids.dedup();
        assert_eq!(ids.len(), MOST);
        assert_eq!(s.decks_json(0)["decks"][3]["count"], 30);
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
