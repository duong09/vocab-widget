//! Đo vốn từ và chọn từ nền còn thiếu.
//!
//! Bài đo trắc nghiệm: mỗi dải tần suất lấy vài từ, mỗi từ chọn một nghĩa trong bốn nghĩa, hoặc nhận là không biết.
//! Chọn bừa thì cứ ba câu sai lại có một câu đúng nhờ may, nên phần đó bị trừ. Con số là ước lượng, luôn hiện dạng khoảng.

use crate::engine::{hash, State};
use crate::phrases::{self, Phrase};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::OnceLock;

/// Hạng cuối của từng dải, xếp theo tần suất trong bảng NGSL with SFI.
const EDGES: [u32; 7] = [1000, 2000, 3000, 4000, 5000, 7000, 10000];
/// Số từ lấy ở mỗi dải.
const EACH: usize = 8;
/// Số nghĩa sai trong mỗi câu.
const WRONG: usize = 3;
/// Chọn sai quá nhiều là đang đoán, kết quả không dùng được.
const MOST_WRONG: f64 = 0.5;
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

/// Một từ của bài đo. Nghĩa đúng đứng đầu, sau đó là các nghĩa sai.
struct Entry {
    word: &'static str,
    band: usize,
    senses: [&'static str; WRONG + 1],
}

fn pool() -> &'static [Entry] {
    static POOL: OnceLock<Vec<Entry>> = OnceLock::new();
    POOL.get_or_init(|| {
        include_str!("../data/do.txt")
            .lines()
            .filter_map(|l| {
                let mut f = l.split('|');
                let (band, word) = (f.next()?.parse::<usize>().ok()?.checked_sub(1)?, f.next()?);
                Some(Entry { word, band, senses: f.collect::<Vec<_>>().try_into().ok()? })
            })
            .collect()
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

/// Một câu của bài đo, các nghĩa đã trộn.
pub struct Question {
    pub word: &'static str,
    pub answer: &'static str,
    pub options: Vec<&'static str>,
}

/// Các câu của một lần đo, đã trộn. `salt` khác nhau thì ra bộ từ khác.
pub fn questions(seed: u64, salt: u64) -> Vec<Question> {
    let seed = hash(seed ^ salt, "do");
    let mut picked: Vec<&Entry> = Vec::new();
    for band in 0..EDGES.len() {
        let mut list: Vec<&Entry> = pool().iter().filter(|e| e.band == band).collect();
        list.sort_by_key(|e| hash(seed, e.word));
        picked.extend(list.into_iter().take(EACH));
    }
    picked.sort_by_key(|e| hash(seed ^ 3, e.word));
    picked
        .into_iter()
        .map(|e| {
            let mut options = e.senses.to_vec();
            options.sort_by_key(|o| hash(hash(seed, e.word), o));
            Question { word: e.word, answer: e.senses[0], options }
        })
        .collect()
}

/// Số câu của một dải: đã hỏi, đúng, sai. Phần còn lại là "không biết".
#[derive(Clone, Copy, Default)]
struct Tally {
    asked: f64,
    right: f64,
    wrong: f64,
}

/// Tính vốn từ theo nghĩa đã chọn, bỏ trống là không biết. Không có kết quả khi đoán quá nhiều hoặc thiếu câu trả lời.
fn measure(answers: &HashMap<&str, &str>, day: i64) -> Option<Measure> {
    let mut tally = [Tally::default(); EDGES.len()];
    for e in pool() {
        let Some(&said) = answers.get(e.word) else { continue };
        let t = &mut tally[e.band];
        t.asked += 1.0;
        t.right += f64::from(said == e.senses[0]);
        t.wrong += f64::from(!said.is_empty() && said != e.senses[0]);
    }
    if tally.iter().any(|t| t.asked == 0.0) {
        return None;
    }
    let sum = |f: fn(&Tally) -> f64| tally.iter().map(f).sum::<f64>();
    if sum(|t| t.wrong) / sum(|t| t.asked) > MOST_WRONG {
        return None;
    }
    let luck = 1.0 / WRONG as f64;
    let (mut mid, mut var) = (0.0, 0.0);
    let mut known = Vec::new();
    for (band, t) in tally.iter().enumerate() {
        let p = (t.right - luck * t.wrong) / t.asked;
        // Cộng nửa câu đúng, nửa câu sai, để dải trả lời đúng hết vẫn còn sai số.
        let (right, wrong) = ((t.right + 0.5) / (t.asked + 1.0), t.wrong / (t.asked + 1.0));
        let mean = right - luck * wrong;
        // Tổng dùng số chưa chặn ở 0, nếu không thì đoán bừa ở các dải lạ vẫn được cộng thêm từ.
        mid += p * size(band);
        var += size(band).powi(2) * (right + luck * luck * wrong - mean * mean) / t.asked;
        known.push(p.max(0.0));
    }
    // Khoảng 80%.
    let half = 1.28 * var.sqrt();
    let most = EDGES[EDGES.len() - 1] as f64;
    let round = |x: f64| ((x.clamp(0.0, most) / 100.0).round() * 100.0) as u32;
    Some(Measure { day, known, low: round(mid - half), high: round(mid + half) })
}

impl State {
    /// Chấm một lần đo và lưu lại khi đủ tin cậy.
    pub fn score_words(&mut self, answers: &HashMap<&str, &str>, day: i64) -> Value {
        let missed: Vec<Value> = pool()
            .iter()
            .filter(|e| answers.get(e.word).is_some_and(|a| !a.is_empty() && *a != e.senses[0]))
            .map(|e| json!({"id": e.word, "text": e.senses[0]}))
            .collect();
        let m = measure(answers, day);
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
        json!({"ok": ok, "missed": missed, "vocab": self.vocab_json()})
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

    /// Trả lời đúng mọi từ ở `bands` dải đầu, các từ còn lại do `rest` chọn.
    fn answers(bands: usize, rest: impl Fn(usize, &Entry) -> &'static str) -> HashMap<&'static str, &'static str> {
        let asked: Vec<&str> = questions(1, 2).iter().map(|q| q.word).collect();
        let list = pool().iter().filter(|e| asked.contains(&e.word)).enumerate();
        list.map(|(i, e)| (e.word, if e.band < bands { e.senses[0] } else { rest(i, e) })).collect()
    }

    fn honest(bands: usize) -> HashMap<&'static str, &'static str> {
        answers(bands, |_, _| "")
    }

    #[test]
    fn a_test_has_every_band_and_changes_with_the_salt() {
        let words = |salt| questions(1, salt).iter().map(|q| q.word).collect::<Vec<_>>();
        assert_eq!(words(2).len(), EDGES.len() * EACH);
        assert_ne!(words(2), words(3));
        let mut places = [0; WRONG + 1];
        for q in questions(1, 2) {
            places[q.options.iter().position(|o| *o == q.answer).unwrap()] += 1;
        }
        assert!(places.iter().all(|n| (5..=25).contains(n)), "{places:?}");
    }

    #[test]
    fn every_word_has_four_different_senses() {
        assert_eq!(pool().len(), include_str!("../data/do.txt").lines().count());
        for (i, e) in pool().iter().enumerate() {
            let mut senses = e.senses.to_vec();
            senses.sort_unstable();
            senses.dedup();
            assert!(senses.len() == WRONG + 1 && senses.iter().all(|s| !s.is_empty() && s.chars().count() <= 30), "{}", e.word);
            assert!(e.band < EDGES.len() && pool()[..i].iter().all(|x| x.word != e.word), "{}", e.word);
        }
        for band in 0..EDGES.len() {
            assert!(pool().iter().filter(|e| e.band == band).count() >= EACH);
        }
    }

    #[test]
    fn the_estimate_follows_the_known_bands() {
        let m = measure(&honest(3), 9).unwrap();
        assert_eq!(m.known, [1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0]);
        assert!(m.low < 3000 && m.high > 3000 && m.low >= 1500 && m.high <= 4500, "{m:?}");
        let all = measure(&honest(7), 9).unwrap();
        assert!(all.high == 10000 && all.low > 8500, "{all:?}");
    }

    #[test]
    fn lucky_guesses_do_not_raise_the_estimate() {
        // Từ dải thứ tư trở đi đều đoán: cứ bốn câu trúng một.
        let guessed = measure(&answers(3, |i, e| e.senses[i % 4]), 9).unwrap();
        assert_eq!(guessed.known, measure(&honest(3), 9).unwrap().known);
        assert!(guessed.low < 3000 && guessed.high > 3000, "{guessed:?}");
    }

    #[test]
    fn guessing_everything_or_missing_answers_gives_no_result() {
        assert!(measure(&answers(0, |i, e| e.senses[i % 4]), 9).is_none());
        assert!(measure(&HashMap::new(), 9).is_none());
        // Nhận là không biết hết thì vẫn là một kết quả.
        assert_eq!(measure(&honest(0), 9).unwrap().low, 0);
    }

    #[test]
    fn gaps_fill_half_of_the_day_and_common_words_come_first() {
        let c = Clock { now: 1_800_000_000, tz: 0 };
        let mut s = State { seed: 7, ..Default::default() };
        s.set_profile("B1", vec!["vstep".into(), "hard".into()], c);
        assert!(s.new_ids(c.day()).iter().all(|id| !bases().contains_key(id.as_str())));
        let learned = s.new_ids(c.day())[0].clone();
        s.pass(&learned, c);
        s.score_words(&honest(1), c.day());
        let new = s.new_ids(c.day());
        assert!(new.contains(&learned));
        let gaps: Vec<usize> = new.iter().filter_map(|id| bases().get(id.as_str()).copied()).collect();
        assert!((4..=6).contains(&gaps.len()), "{new:?}");
        // Dải 1.000 từ đầu đã biết hết, nên bắt đầu từ dải kế tiếp.
        assert!(gaps.iter().all(|b| *b == 1), "{gaps:?}");
        assert!(s.vocab_json()["gaps"].as_u64().unwrap() > 100);
        // Biết hết thì không cần bù nữa.
        s.score_words(&honest(7), c.day());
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
