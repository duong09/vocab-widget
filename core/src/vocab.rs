//! Đo vốn từ và chọn từ nền còn thiếu.
//!
//! Bài đo kiểu "biết hay không biết" (Meara và Buxton, 1987): mỗi dải tần suất lấy vài từ, trộn với từ không có thật.
//! Tỉ lệ nhận bừa từ không có thật được trừ khỏi tỉ lệ biết, nên con số là ước lượng, luôn hiện dạng khoảng.

use crate::engine::{hash, State};
use crate::phrases::{self, Phrase};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::OnceLock;

/// Hạng cuối của từng dải, xếp theo tần suất trong bảng NGSL with SFI.
const EDGES: [u32; 7] = [1000, 2000, 3000, 4000, 5000, 7000, 10000];
/// Số từ thật lấy ở mỗi dải và số từ không có thật.
const EACH: usize = 8;
const FAKES: usize = 20;
/// Nhận quá nhiều từ không có thật thì kết quả không dùng được.
const MOST_FALSE: f64 = 0.35;
/// Biết từ mức này trở lên thì coi như dải đã đủ, không cần bù.
const FULL: f64 = 0.9;

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Measure {
    pub day: i64,
    /// Tỉ lệ biết của từng dải, đã trừ phần đoán.
    pub known: Vec<f64>,
    pub low: u32,
    pub high: u32,
}

fn size(band: usize) -> f64 {
    (EDGES[band] - if band == 0 { 0 } else { EDGES[band - 1] }) as f64
}

/// Từ của bài đo và dải của nó. Dải 0 là từ không có thật.
fn pool() -> &'static HashMap<&'static str, usize> {
    static POOL: OnceLock<HashMap<&'static str, usize>> = OnceLock::new();
    POOL.get_or_init(|| {
        include_str!("../data/do.txt").lines().filter_map(|l| l.split_once('|')).filter_map(|(b, w)| Some((w, b.parse().ok()?))).collect()
    })
}

/// Dải tần suất của các cụm dạy từ nền, theo mã cụm.
fn bases() -> &'static HashMap<&'static str, usize> {
    static BASES: OnceLock<HashMap<&'static str, usize>> = OnceLock::new();
    BASES.get_or_init(|| {
        include_str!("../data/nen.txt")
            .lines()
            .filter_map(|l| {
                let mut f = l.split('|');
                let (id, _, rank) = (f.next()?, f.next()?, f.next()?.parse::<u32>().ok()?);
                Some((id, EDGES.iter().position(|e| rank <= *e).unwrap_or(EDGES.len() - 1)))
            })
            .collect()
    })
}

/// Các từ của một lần đo, đã trộn. `salt` khác nhau thì ra bộ từ khác.
pub fn words(seed: u64, salt: u64) -> Vec<(&'static str, bool)> {
    let seed = hash(seed ^ salt, "do");
    let mut out: Vec<(&'static str, bool)> = Vec::new();
    for band in 0..=EDGES.len() {
        let mut list: Vec<&'static str> = pool().iter().filter(|(_, b)| **b == band).map(|(w, _)| *w).collect();
        list.sort_by_key(|w| hash(seed, w));
        out.extend(list.into_iter().take(if band == 0 { FAKES } else { EACH }).map(|w| (w, band > 0)));
    }
    out.sort_by_key(|(w, _)| hash(seed ^ 3, w));
    out
}

/// Tính vốn từ. Trả về tỉ lệ nhận bừa và kết quả, không có kết quả khi nhận bừa quá nhiều hoặc thiếu câu trả lời.
fn measure(asked: &[&str], yes: &[&str], day: i64) -> (f64, Option<Measure>) {
    let mut total = [0f64; EDGES.len() + 1];
    let mut said = [0f64; EDGES.len() + 1];
    for w in asked {
        if let Some(&b) = pool().get(w) {
            total[b] += 1.0;
            said[b] += yes.contains(w) as u8 as f64;
        }
    }
    if total.contains(&0.0) {
        return (0.0, None);
    }
    let wrong = said[0] / total[0];
    if wrong > MOST_FALSE {
        return (wrong, None);
    }
    let mut known = Vec::new();
    let (mut mid, mut var) = (0.0, 0.0);
    for b in 1..=EDGES.len() {
        let hit = said[b] / total[b];
        let p = ((hit - wrong) / (1.0 - wrong)).clamp(0.0, 1.0);
        // Cộng nửa câu đúng, nửa câu sai, để dải trả lời đúng hết vẫn còn sai số.
        let soft = (said[b] + 0.5) / (total[b] + 1.0);
        mid += p * size(b - 1);
        var += (size(b - 1) / (1.0 - wrong)).powi(2) * soft * (1.0 - soft) / total[b];
        known.push(p);
    }
    // Khoảng 80%.
    let half = 1.28 * var.sqrt();
    let most = EDGES[EDGES.len() - 1] as f64;
    let round = |x: f64| ((x.clamp(0.0, most) / 100.0).round() * 100.0) as u32;
    (wrong, Some(Measure { day, known, low: round(mid - half), high: round(mid + half) }))
}

impl State {
    /// Chấm một lần đo và lưu lại khi đủ tin cậy.
    pub fn score_words(&mut self, asked: &[&str], yes: &[&str], day: i64) -> Value {
        let (wrong, m) = measure(asked, yes, day);
        let fakes: Vec<&&str> = yes.iter().filter(|w| pool().get(**w) == Some(&0)).collect();
        let ok = m.is_some();
        if let Some(m) = m {
            self.vocab.retain(|x| x.day != day);
            self.vocab.push(m);
            // Chọn lại từ mới của hôm nay theo kết quả. Cụm đã thuộc hôm nay vẫn được giữ.
            if self.onboarded {
                self.plan = None;
                self.pin = None;
                self.ensure_plan(day);
            }
        }
        json!({"ok": ok, "wrong": wrong, "fakes": fakes, "vocab": self.vocab_json()})
    }

    pub fn vocab_json(&self) -> Value {
        let Some(m) = self.vocab.last() else { return Value::Null };
        let ids = self.gap_ids();
        json!({
            "day": m.day, "low": m.low, "high": m.high, "top": EDGES[EDGES.len() - 1],
            "bands": m.known.iter().zip(EDGES).map(|(k, e)| json!({"to": e, "known": (k * 100.0).round() as i64})).collect::<Vec<_>>(),
            "gaps": ids.len(), "learned": ids.iter().filter(|id| self.prog(id).class > 0).count(),
            "before": self.vocab.iter().rev().nth(1).map(|b| json!({"low": b.low, "high": b.high})),
        })
    }

    /// Cụm dạy từ nền ở các dải còn thiếu, dải thông dụng nhất đi trước.
    fn gap_ids(&self) -> Vec<&'static str> {
        let Some(m) = self.vocab.last() else { return vec![] };
        let mut list: Vec<(usize, &'static str)> =
            bases().iter().filter(|(_, b)| m.known.get(**b).is_some_and(|k| *k < FULL)).map(|(id, b)| (*b, *id)).collect();
        list.sort_by_key(|(b, id)| (*b, hash(self.seed, id)));
        list.into_iter().map(|(_, id)| id).collect()
    }

    /// Cụm bù từ nền chưa học, theo thứ tự nên học.
    pub(crate) fn gaps(&self) -> Vec<&'static Phrase> {
        self.gap_ids().into_iter().filter(|id| self.prog(id).class == 0).filter_map(phrases::get).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::engine::Clock;

    fn asked() -> Vec<&'static str> {
        words(1, 2).into_iter().map(|w| w.0).collect()
    }

    fn up_to(band: usize) -> Vec<&'static str> {
        asked().into_iter().filter(|w| (1..=band).contains(&pool()[w])).collect()
    }

    #[test]
    fn a_test_has_every_band_and_changes_with_the_salt() {
        let w = words(1, 2);
        assert_eq!(w.len(), EDGES.len() * EACH + FAKES);
        assert_eq!(w.iter().filter(|x| !x.1).count(), FAKES);
        assert_ne!(w, words(1, 3));
    }

    #[test]
    fn the_estimate_follows_the_known_bands() {
        let m = measure(&asked(), &up_to(3), 9).1.unwrap();
        assert_eq!(m.known, [1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0]);
        assert!(m.low < 3000 && m.high > 3000 && m.low >= 1500 && m.high <= 4500, "{m:?}");
        let all = measure(&asked(), &up_to(7), 9).1.unwrap();
        assert!(all.high == 10000 && all.low > 8500, "{all:?}");
    }

    #[test]
    fn guessing_lowers_or_cancels_the_result() {
        let (w, m) = measure(&asked(), &asked(), 9);
        assert!(w == 1.0 && m.is_none());
        let mut some = up_to(3);
        some.extend(words(1, 2).iter().filter(|x| !x.1).take(4).map(|x| x.0));
        // Nhận bừa 20% thì phần đoán ở các dải lạ bị trừ hết.
        some.extend(asked().into_iter().filter(|w| pool()[w] == 5).take(2));
        let m = measure(&asked(), &some, 9).1.unwrap();
        assert!(m.known[2] == 1.0 && m.known[4] < 0.1, "{m:?}");
        assert!(measure(&[], &[], 9).1.is_none());
    }

    #[test]
    fn gaps_fill_half_of_the_day_and_common_words_come_first() {
        let c = Clock { now: 1_800_000_000, tz: 0 };
        let mut s = State { seed: 7, ..Default::default() };
        s.set_profile("B1", vec!["vstep".into(), "hard".into()], c);
        assert!(s.new_ids(c.day()).iter().all(|id| !bases().contains_key(id.as_str())));
        let learned = s.new_ids(c.day())[0].clone();
        s.pass(&learned, c);
        s.score_words(&asked(), &up_to(1), c.day());
        let new = s.new_ids(c.day());
        assert!(new.contains(&learned));
        let gaps: Vec<usize> = new.iter().filter_map(|id| bases().get(id.as_str()).copied()).collect();
        assert!((4..=6).contains(&gaps.len()), "{new:?}");
        // Dải 1.000 từ đầu đã biết hết, nên bắt đầu từ dải kế tiếp.
        assert!(gaps.iter().all(|b| *b == 1), "{gaps:?}");
        assert!(s.vocab_json()["gaps"].as_u64().unwrap() > 100);
        // Biết hết thì không cần bù nữa.
        s.score_words(&asked(), &up_to(7), c.day());
        assert!(s.vocab.len() == 1 && s.gaps().is_empty());
    }

    #[test]
    fn every_base_phrase_exists_and_holds_its_word() {
        assert!(bases().len() > 200);
        for l in include_str!("../data/nen.txt").lines() {
            let f: Vec<&str> = l.split('|').collect();
            let p = phrases::get(f[0]).unwrap_or_else(|| panic!("{l}"));
            assert!(p.samples.len() >= 2 && p.topics().any(|t| t == "core" || t == "acad"), "{l}");
        }
    }
}
