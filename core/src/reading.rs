//! Bài đọc mỗi ngày: chọn bài có nhiều cụm đang học nhất, và chia bài thành từng chữ để chạm xem nghĩa.

use crate::engine::{Clock, State};
use crate::phrases;
use crate::text::{find_tokens, tokens};
use serde_json::{json, Value};
use std::sync::OnceLock;

fn all() -> &'static [Value] {
    static R: OnceLock<Vec<Value>> = OnceLock::new();
    R.get_or_init(|| serde_json::from_str(include_str!("../data/readings.json")).expect("readings.json"))
}

fn ids(v: &Value) -> Vec<String> {
    v["ids"].as_array().into_iter().flatten().filter_map(|x| x.as_str().map(String::from)).collect()
}

/// Mỗi đoạn thành một danh sách chữ. Chữ thuộc một cụm trong `ids` có kèm mã cụm.
pub fn layout(paragraphs: &Value, ids: &[String]) -> Value {
    let list = ids.iter().filter_map(|id| phrases::get(id)).map(|p| (p.id, tokens(p.text))).collect::<Vec<_>>();
    let one = |para: &str| -> Value {
        let all = tokens(para);
        let mut owner: Vec<Option<&str>> = vec![None; all.len()];
        for (id, phrase) in &list {
            let mut from = 0;
            while let Some((a, b)) = find_tokens(&all[from..], phrase) {
                let (a, b) = (a + from, b + from);
                // Hai cụm chồng nhau thì cụm đứng trước trong danh sách được giữ.
                if owner[a..=b].iter().all(Option::is_none) {
                    owner[a..=b].iter_mut().for_each(|o| *o = Some(*id));
                }
                from = b + 1;
            }
        }
        let mut n = 0;
        para.split_whitespace()
            .map(|w| {
                let count = tokens(w).len();
                let id = owner[n..n + count].iter().flatten().next();
                n += count;
                json!({"t": w, "id": id.copied().unwrap_or("")})
            })
            .collect()
    };
    paragraphs.as_array().into_iter().flatten().filter_map(Value::as_str).map(one).collect()
}

impl State {
    fn reading_score(&self, v: &Value, day: i64) -> i64 {
        let new = self.new_ids(day);
        let phrases: i64 = ids(v)
            .iter()
            .map(|id| {
                let class = self.prog(id).class;
                if self.is_due(id, day) || new.contains(id) { 3 } else if class > 0 { 2 } else { 0 }
            })
            .sum();
        let topic = v["topic"].as_str().unwrap_or("");
        phrases + if self.topics.iter().any(|t| t == topic) { 2 } else { 0 }
    }

    /// Bài của hôm nay giữ nguyên cả ngày. `next` là người học muốn bài khác.
    pub fn choose_reading(&mut self, clock: Clock, next: bool) -> &'static Value {
        let day = clock.day();
        let get = |id: &str| all().iter().find(|v| v["id"] == id);
        let now = self.reading.as_ref().filter(|r| r.0 == day).map(|r| r.1.clone());
        if let (false, Some(v)) = (next, now.as_deref().and_then(get)) {
            return v;
        }
        // Bài chưa đọc trước, rồi tới bài đọc đã lâu nhất. Bài vừa bỏ qua xếp cuối trong ngày.
        let best = all()
            .iter()
            .filter(|v| Some(v["id"].as_str().unwrap_or("")) != now.as_deref())
            .min_by_key(|v| {
                let id = v["id"].as_str().unwrap_or("");
                (self.reads.get(id).copied().unwrap_or(0), -self.reading_score(v, day), crate::engine::hash(self.seed, id))
            })
            .unwrap_or(&all()[0]);
        if let (true, Some(old)) = (next, now) {
            self.reads.entry(old).and_modify(|d| *d = (*d).max(1)).or_insert(1);
        }
        self.reading = Some((day, best["id"].as_str().unwrap_or("").to_string()));
        best
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_reading_is_complete() {
        let mut seen = std::collections::HashSet::new();
        for v in all() {
            let id = v["id"].as_str().unwrap();
            assert!(seen.insert(id));
            let paras = v["paragraphs"].as_array().unwrap();
            let words: usize = paras.iter().map(|p| p.as_str().unwrap().split_whitespace().count()).sum();
            assert!((150..=300).contains(&words), "{id}: {words} từ");
            let q = v["questions"].as_array().unwrap();
            assert!(q.len() >= 3, "{id}");
            for q in q {
                let o = q["options"].as_array().unwrap();
                assert!(o.len() == 4 && (q["answer"].as_u64().unwrap() as usize) < 4 && q["why"] != "", "{id}");
            }
            let ids = ids(v);
            assert!(ids.len() >= 6, "{id}: {} cụm", ids.len());
            let marked: std::collections::HashSet<String> = layout(&v["paragraphs"], &ids)
                .as_array().unwrap().iter().flat_map(|p| p.as_array().unwrap()).map(|w| w["id"].as_str().unwrap().to_string()).collect();
            for p in &ids {
                assert!(phrases::get(p).is_some() && marked.contains(p), "{id}: không thấy cụm {p}");
            }
            let text = tokens(&paras.iter().map(|p| p.as_str().unwrap()).collect::<Vec<_>>().join(" "));
            for g in v["gloss"].as_array().unwrap() {
                let w = g["word"].as_str().unwrap();
                assert!(find_tokens(&text, &tokens(w)).is_some(), "{id}: không thấy chữ {w}");
            }
        }
        assert!(seen.len() >= 10);
    }

    #[test]
    fn todays_reading_is_stable_and_changes_daily() {
        let mut s = State { seed: 42, ..Default::default() };
        let c = |d: i64| Clock { now: 1_800_000_000 + d * 86_400, tz: 25_200 };
        s.set_profile("B1", vec!["vstep".into()], c(0));
        let mut seen = std::collections::HashSet::new();
        for d in 0..all().len() as i64 {
            s.ensure_plan(c(d).day());
            let id = s.choose_reading(c(d), false)["id"].clone();
            assert_eq!(s.choose_reading(c(d), false)["id"], id);
            s.reads.insert(id.as_str().unwrap().into(), c(d).day());
            assert!(seen.insert(id.to_string()), "chưa đọc hết thì không lặp bài");
        }
        let today = s.choose_reading(c(99), false)["id"].clone();
        assert_ne!(s.choose_reading(c(99), true)["id"], today);
    }
}
