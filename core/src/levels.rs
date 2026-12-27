//! Phần Luyện tập: chia cụm từ thành các cấp từ dễ tới khó, mỗi cấp có một bài kiểm tra 10 câu.

use crate::engine::{hash, State};
use crate::phrases::{self, level_rank, Phrase, Sample, OWN};
use crate::{cap, text};
use serde_json::{json, Value};
use std::collections::BTreeMap;

/// Số cụm trong một cấp.
const SIZE: usize = 5;

/// Số câu đúng cần có để qua cấp: từ 80%.
pub fn need(total: usize) -> usize {
    (total * 8).div_ceil(10)
}

impl State {
    /// Cụm của mọi cấp. Cấp đã qua giữ nguyên, phần còn lại xếp từ dễ tới khó theo chủ đề đang học.
    pub fn levels(&self) -> Vec<Vec<&'static Phrase>> {
        let mut out: Vec<Vec<&'static Phrase>> =
            self.cleared.iter().map(|l| l.iter().filter_map(|id| phrases::get(id)).collect()).collect();
        let used: Vec<&str> = out.iter().flatten().map(|p| p.id).collect();
        // Trong cùng độ khó, lấy lần lượt từng nhóm để cấp nào cũng có đủ hai mục đích.
        let mut groups: BTreeMap<(i32, &str), Vec<&'static Phrase>> = BTreeMap::new();
        for p in phrases::all().iter().filter(|p| self.in_topics(p) && !used.contains(&p.id)) {
            groups.entry((level_rank(p.level), self.purpose(p))).or_default().push(p);
        }
        let mut rest: Vec<(i32, usize, &'static Phrase)> = Vec::new();
        for ((rank, _), mut list) in groups {
            list.sort_by_key(|p| hash(self.seed, p.id));
            rest.extend(list.into_iter().enumerate().map(|(i, p)| (rank, i, p)));
        }
        rest.sort_by_key(|(rank, i, _)| (*rank, *i));
        let rest: Vec<&'static Phrase> = rest.into_iter().map(|r| r.2).collect();
        let first = out.len();
        out.extend(rest.chunks(SIZE).map(<[_]>::to_vec));
        // Cấp cuối quá ít cụm thì nhập vào cấp trước.
        if out.len() > first + 1 && out.last().is_some_and(|l| l.len() < SIZE) {
            let tail = out.pop().unwrap_or_default();
            if let Some(l) = out.last_mut() {
                l.extend(tail);
            }
        }
        out
    }

    pub fn levels_json(&self) -> Value {
        let done = self.cleared.len();
        let list: Value = self
            .levels()
            .iter()
            .enumerate()
            .map(|(i, l)| {
                let hardest = l.iter().max_by_key(|p| level_rank(p.level)).map_or("", |p| p.level);
                json!({"n": i + 1, "level": hardest, "done": i < done, "open": i <= done})
            })
            .collect();
        json!({"levels": list})
    }

    /// Ghi kết quả bài kiểm tra. Đủ điểm ở cấp đang mở thì mở cấp sau.
    pub fn finish_level(&mut self, n: usize, right: usize, total: usize) -> bool {
        let passed = total > 0 && right >= need(total);
        if passed && n == self.cleared.len() + 1 {
            if let Some(l) = self.levels().get(n - 1) {
                self.cleared.push(l.iter().map(|p| p.id.to_string()).collect());
            }
        }
        passed
    }

    /// Ba cụm khác làm đáp án sai, cùng mục đích và ưu tiên cùng loại, không trùng nghĩa.
    fn wrong(&self, right: &'static Phrase, seed: u64) -> Vec<&'static Phrase> {
        let mut list: Vec<&'static Phrase> =
            phrases::all().iter().filter(|p| (right.topic == OWN || p.group() == right.group()) && p.vi != right.vi && p.en != right.en).collect();
        list.sort_by_key(|p| (p.kind != right.kind, hash(seed, p.id)));
        let mut out: Vec<&'static Phrase> = Vec::new();
        for p in list {
            if out.len() < 3 && out.iter().all(|o| o.vi != p.vi && o.en != p.en) {
                out.push(p);
            }
        }
        out
    }

    fn single(&self, form: &str, p: &'static Phrase, sample: Sample, seed: u64) -> Value {
        let mut four = self.wrong(p, seed);
        four.push(p);
        four.sort_by_key(|o| hash(seed ^ 11, o.id));
        let show = |o: &Phrase| match form {
            "definition" => cap(o.en),
            "fill" | "reverse" => o.text.to_string(),
            _ => cap(o.vi),
        };
        let options: Value = four.iter().map(|o| json!({"id": o.id, "text": show(o)})).collect();
        let (title, prompt, hint) = match form {
            "definition" => ("Chọn định nghĩa đúng nhất", p.text.to_string(), ""),
            // Có câu dịch kèm theo để chỉ một cụm điền được.
            "fill" => ("Hoàn thành câu", text::blank(sample.en, p.text), sample.vi),
            "reverse" => ("Cụm nào có nghĩa này?", cap(p.vi), ""),
            "listen" => ("Nghe và chọn nghĩa đúng", String::new(), ""),
            _ => ("Chọn nghĩa đúng", p.text.to_string(), ""),
        };
        let why = match form {
            "definition" => format!("“{}” nghĩa là: {}.", p.text, cap(p.en)),
            "fill" => sample.en.to_string(),
            _ => format!("“{}” nghĩa là “{}”.", p.text, cap(p.vi)),
        };
        json!({
            "form": form, "title": title, "prompt": prompt, "hint": hint, "say": p.text,
            "options": options, "answer": p.id, "why": why, "pairs": [], "phrases": [p.id],
        })
    }

    /// Ba vòng trắc nghiệm của phần học từ, dễ trước khó sau: hiểu nghĩa, nhớ ngược từ tiếng Việt, dùng trong câu.
    pub fn lesson_json(&self, id: &str, salt: u64, day: i64) -> Value {
        let Some(p) = phrases::get(id) else { return json!({"questions": []}) };
        let seed = hash(self.seed ^ salt, id);
        let questions: Value = ["definition", "reverse", "fill"]
            .iter()
            .map(|form| self.single(form, p, p.sample(self.sample_no(id, day)), hash(seed, form)))
            .collect();
        json!({"questions": questions})
    }

    fn matching(list: &[&'static Phrase], seed: u64) -> Value {
        let pair = |p: &&'static Phrase| json!({"id": p.id, "text": p.text});
        let left: Value = list.iter().map(pair).collect();
        let mut right = list.to_vec();
        right.sort_by_key(|p| hash(seed ^ 23, p.id));
        let ids: Vec<&str> = list.iter().map(|p| p.id).collect();
        let options: Value = right.iter().map(|p| json!({"id": p.id, "text": cap(p.vi)})).collect();
        json!({
            "form": "match", "title": "Ghép cụm với nghĩa", "prompt": "", "hint": "", "say": "",
            "options": options, "answer": "", "why": "", "pairs": left, "phrases": ids,
        })
    }

    /// Bài kiểm tra của cấp `n`. `salt` đổi thì thứ tự câu và đáp án đổi.
    pub fn quiz_json(&self, n: usize, salt: u64) -> Value {
        let levels = self.levels();
        let Some(level) = n.checked_sub(1).filter(|i| *i <= self.cleared.len()).and_then(|i| levels.get(i)) else {
            return json!({"questions": []});
        };
        let seed = hash(self.seed ^ salt, &n.to_string());
        let mut list = level.clone();
        list.sort_by_key(|p| hash(seed, p.id));
        // Mỗi cụm gặp hai lần ở hai dạng khác nhau, câu ghép cặp nằm giữa.
        let forms = ["definition", "meaning", "fill", "listen", "match", "definition", "fill", "listen", "meaning", "fill"];
        let mut at = 0;
        let questions: Value = forms
            .iter()
            .enumerate()
            .map(|(i, form)| {
                let seed = hash(seed, &i.to_string());
                if *form == "match" {
                    let mut four: Vec<&'static Phrase> = Vec::new();
                    for p in list.iter().rev() {
                        if four.len() < 4 && four.iter().all(|o| o.vi != p.vi) {
                            four.push(p);
                        }
                    }
                    Self::matching(&four, seed)
                } else {
                    at += 1;
                    let p = list[(at - 1) % list.len()];
                    self.single(form, p, p.sample(seed as usize % 97), seed)
                }
            })
            .collect();
        json!({"questions": questions, "need": need(forms.len())})
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::engine::Clock;
    use std::collections::BTreeSet;

    fn learner(topics: &[&str]) -> State {
        let mut s = State { seed: 42, ..Default::default() };
        s.set_profile("B1", topics.iter().map(|t| t.to_string()).collect(), Clock { now: 1_800_000_000, tz: 25_200 });
        s
    }

    #[test]
    fn levels_cover_every_phrase_once_from_easy_to_hard() {
        let s = learner(&[]);
        let l = s.levels();
        let n = phrases::all().len();
        assert!(l.len() == n.div_ceil(SIZE) || l.len() == n / SIZE);
        let ids: BTreeSet<&str> = l.iter().flatten().map(|p| p.id).collect();
        assert_eq!(ids.len(), phrases::all().len());
        let ranks: Vec<i32> = l.iter().flatten().map(|p| level_rank(p.level)).collect();
        assert!(ranks.windows(2).all(|w| w[0] <= w[1]));
    }

    #[test]
    fn eight_of_ten_opens_the_next_level() {
        let mut s = learner(&["vstep"]);
        assert!(!s.finish_level(1, 7, 10));
        assert!(s.cleared.is_empty());
        assert!(s.finish_level(1, 8, 10));
        assert!(s.finish_level(1, 10, 10), "làm lại cấp cũ");
        assert_eq!(s.cleared.len(), 1);
        s.finish_level(5, 10, 10);
        assert_eq!(s.cleared.len(), 1, "không nhảy cấp");
        assert!(s.quiz_json(3, 0)["questions"].as_array().unwrap().is_empty());
    }

    #[test]
    fn changing_topics_keeps_cleared_levels() {
        let mut s = learner(&["vstep"]);
        s.finish_level(1, 10, 10);
        let first: Vec<&str> = s.levels()[0].iter().map(|p| p.id).collect();
        s.topics = vec!["kid_daily".into()];
        let l = s.levels();
        assert_eq!(l[0].iter().map(|p| p.id).collect::<Vec<_>>(), first);
        assert!(l[1..].iter().flatten().all(|p| p.topics().any(|t| t == "kid_daily")));
    }

    #[test]
    fn every_lesson_has_three_kinds_of_questions() {
        let s = learner(&[]);
        for p in phrases::all() {
            let v = s.lesson_json(p.id, 3, 0);
            let q = v["questions"].as_array().unwrap();
            let forms: BTreeSet<&str> = q.iter().map(|q| q["form"].as_str().unwrap()).collect();
            assert_eq!(forms.len(), 3);
            for q in q {
                let o = q["options"].as_array().unwrap();
                let texts: BTreeSet<&str> = o.iter().map(|x| x["text"].as_str().unwrap()).collect();
                assert_eq!(texts.len(), 4, "đáp án trùng: {q}");
                assert!(o.iter().any(|x| x["id"] == p.id));
                assert!(!q["prompt"].as_str().unwrap().is_empty());
            }
        }
    }

    #[test]
    fn every_quiz_is_answerable() {
        let mut s = learner(&[]);
        for n in 1..=s.levels().len() {
            for salt in 0..5 {
                let v = s.quiz_json(n, salt);
                let q = v["questions"].as_array().unwrap();
                assert_eq!(q.len(), 10);
                for q in q {
                    let o = q["options"].as_array().unwrap();
                    assert_eq!(o.len(), 4);
                    let texts: BTreeSet<&str> = o.iter().map(|x| x["text"].as_str().unwrap()).collect();
                    assert_eq!(texts.len(), 4, "đáp án trùng: {q}");
                    if q["form"] == "match" {
                        assert_eq!(q["pairs"].as_array().unwrap().len(), 4);
                    } else {
                        assert_eq!(o.iter().filter(|x| x["id"] == q["answer"]).count(), 1);
                    }
                    if q["form"] == "fill" {
                        assert!(q["prompt"].as_str().unwrap().contains("____") && q["hint"] != "");
                    }
                }
                let forms: BTreeSet<(&str, &str)> = q
                    .iter()
                    .filter(|q| q["form"] != "match")
                    .map(|q| (q["form"].as_str().unwrap(), q["answer"].as_str().unwrap()))
                    .collect();
                assert_eq!(forms.len(), 9, "không hỏi lại cùng một câu");
            }
            assert!(s.finish_level(n, 10, 10));
        }
        assert_eq!(s.cleared.len(), s.levels().len());
    }
}
