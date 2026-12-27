//! Luyện đề Reading: đề nằm sẵn trong app, lõi chấm bài và giữ kết quả. Đề do app soạn theo định dạng thi, không phải đề thi thật.

use crate::engine::State;
use crate::text::tokens;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::BTreeMap;
use std::sync::OnceLock;

/// Một lần nộp bài. `answers` giữ câu trả lời theo số câu; chỉ lần nộp mới nhất của mỗi đề còn giữ.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Attempt {
    pub exam: String,
    pub parts: Vec<usize>,
    pub full: bool,
    pub seconds: i64,
    pub day: i64,
    pub right: usize,
    pub total: usize,
    pub answers: BTreeMap<u32, String>,
}

fn all() -> &'static [Value] {
    static E: OnceLock<Vec<Value>> = OnceLock::new();
    E.get_or_init(|| serde_json::from_str(include_str!("../data/exams.json")).expect("exams.json"))
}

fn list(v: &Value) -> impl Iterator<Item = &Value> {
    v.as_array().into_iter().flatten()
}

fn get(id: &str) -> Option<&'static Value> {
    all().iter().find(|e| e["id"] == id)
}

/// Các câu của những phần đã chọn.
fn questions(exam: &'static Value, parts: &[usize]) -> Vec<&'static Value> {
    let picked = list(&exam["parts"]).enumerate().filter(|(i, _)| parts.contains(i)).map(|(_, p)| p);
    picked.flat_map(|p| list(&p["groups"])).flat_map(|g| list(&g["questions"])).collect()
}

/// Bỏ mạo từ đứng đầu, vì người học hay gõ thêm.
fn plain(s: &str) -> Vec<String> {
    let mut t = tokens(s);
    if t.len() > 1 && ["a", "an", "the"].contains(&t[0].as_str()) {
        t.remove(0);
    }
    t
}

fn correct(q: &Value, given: &str) -> bool {
    let mut keys = list(&q["answer"]).filter_map(Value::as_str);
    if q["type"] == "text" {
        let given = plain(given);
        !given.is_empty() && keys.any(|k| plain(k) == given)
    } else {
        keys.any(|k| k == given)
    }
}

fn number(q: &Value) -> u32 {
    q["n"].as_u64().unwrap_or(0) as u32
}

impl State {
    fn last_exam(&self, id: &str) -> Option<&Attempt> {
        self.exams.iter().rev().find(|a| a.exam == id)
    }

    pub fn exams_json(&self) -> Value {
        let one = |e: &'static Value| -> Value {
            let id = e["id"].as_str().unwrap_or("");
            let parts: Vec<Value> = list(&e["parts"])
                .enumerate()
                .map(|(i, p)| json!({"name": p["name"], "minutes": p["minutes"], "count": questions(e, &[i]).len()}))
                .collect();
            let total: u64 = parts.iter().filter_map(|p| p["count"].as_u64()).sum();
            let last = self.last_exam(id).map(|a| json!({"right": a.right, "total": a.total, "full": a.full, "parts": a.parts}));
            json!({
                "id": id, "kind": e["kind"], "title": e["title"], "minutes": e["minutes"], "total": total,
                "parts": parts, "last": last, "draft": self.exam_drafts.contains_key(id),
            })
        };
        json!({"exams": all().iter().map(one).collect::<Vec<_>>()})
    }

    /// Cả đề, kèm bài đang làm dở nếu có.
    pub fn exam_json(&self, id: &str) -> Value {
        match get(id) {
            Some(e) => json!({"exam": e, "draft": self.exam_drafts.get(id)}),
            None => json!({"error": "không có đề này"}),
        }
    }

    /// Giữ bài làm dở. `draft` rỗng là bỏ bài đó.
    pub fn save_draft(&mut self, id: &str, draft: &Value) {
        if draft.is_object() && get(id).is_some() {
            self.exam_drafts.insert(id.into(), draft.clone());
        } else {
            self.exam_drafts.remove(id);
        }
    }

    pub fn submit_exam(&mut self, id: &str, req: &Value, day: i64) -> Value {
        let Some(exam) = get(id) else { return json!({"error": "không có đề này"}) };
        let parts: Vec<usize> = list(&req["parts"]).filter_map(|p| p.as_u64().map(|n| n as usize)).collect();
        let asked = questions(exam, &parts);
        if asked.is_empty() {
            return json!({"error": "chưa chọn phần nào"});
        }
        let answers: BTreeMap<u32, String> = asked
            .iter()
            .filter_map(|q| {
                let given = req["answers"][number(q).to_string()].as_str().unwrap_or("").trim();
                (!given.is_empty()).then(|| (number(q), given.to_string()))
            })
            .collect();
        let right = asked.iter().filter(|q| answers.get(&number(q)).is_some_and(|a| correct(q, a))).count();
        self.exams.iter_mut().filter(|a| a.exam == id).for_each(|a| a.answers.clear());
        self.exams.push(Attempt {
            exam: id.into(),
            full: parts.len() == list(&exam["parts"]).count(),
            seconds: req["seconds"].as_i64().unwrap_or(0),
            total: asked.len(),
            parts,
            day,
            right,
            answers,
        });
        self.exam_drafts.remove(id);
        self.exam_result(id)
    }

    /// Kết quả lần nộp gần nhất: đúng hay sai từng câu, câu bỏ trống không có trong `answers`.
    pub fn exam_result(&self, id: &str) -> Value {
        let (Some(exam), Some(a)) = (get(id), self.last_exam(id)) else { return json!({"error": "chưa làm đề này"}) };
        let marks: BTreeMap<u32, bool> =
            questions(exam, &a.parts).iter().map(|q| (number(q), a.answers.get(&number(q)).is_some_and(|g| correct(q, g)))).collect();
        json!({
            "right": a.right, "total": a.total, "skipped": a.total - a.answers.len(), "seconds": a.seconds,
            "full": a.full, "parts": a.parts, "answers": a.answers, "marks": marks,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parts_of(e: &Value) -> Vec<usize> {
        (0..list(&e["parts"]).count()).collect()
    }

    #[test]
    fn every_exam_follows_its_format() {
        // Số câu từng phần và số phút theo định dạng của đơn vị tổ chức thi.
        let want = [("ielts1", 60, vec![13, 13, 14]), ("vstep1", 60, vec![10, 10, 10, 10]), ("toeic1", 75, vec![30, 16, 54])];
        for (id, minutes, counts) in want {
            let e = get(id).unwrap();
            assert_eq!(e["minutes"], minutes);
            let got: Vec<usize> = parts_of(e).into_iter().map(|i| questions(e, &[i]).len()).collect();
            assert_eq!(got, counts, "{id}");
            assert_eq!(list(&e["parts"]).filter_map(|p| p["minutes"].as_i64()).sum::<i64>(), minutes, "{id}");
            let numbers: Vec<u32> = questions(e, &parts_of(e)).iter().map(|q| number(q)).collect();
            assert!(numbers.windows(2).all(|w| w[1] == w[0] + 1), "{id}");
        }
    }

    #[test]
    fn every_question_has_one_answer_and_a_reason() {
        for e in all() {
            for p in list(&e["parts"]) {
                for g in list(&p["groups"]) {
                    let text = tokens(&list(&g["text"]).filter_map(Value::as_str).collect::<Vec<_>>().join(" ")).join(" ");
                    for q in list(&g["questions"]) {
                        let n = number(q);
                        assert!(q["why"].as_str().is_some_and(|w| w.len() > 20), "{n}");
                        let keys: Vec<&str> = list(&q["answer"]).filter_map(Value::as_str).collect();
                        if q["type"] == "text" {
                            assert!(text.contains(&tokens(keys[0]).join(" ")), "{n}: {keys:?}");
                        } else {
                            assert_eq!(keys.len(), 1, "{n}");
                            assert_eq!(list(&q["options"]).filter(|o| o["k"] == keys[0]).count(), 1, "{n}");
                        }
                        if q["type"] == "mc" {
                            assert_eq!(list(&q["options"]).count(), 4, "{n}");
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn grading_counts_right_wrong_and_skipped() {
        let mut s = State::default();
        let e = get("ielts1").unwrap();
        let mut given = serde_json::Map::new();
        for q in questions(e, &[0]) {
            given.insert(number(q).to_string(), q["answer"][0].clone());
        }
        given.insert("1".into(), json!("FALSE"));
        given.insert("8".into(), json!("The Rings "));
        given.remove("2");
        // Câu của phần không chọn thì không tính.
        given.insert("20".into(), json!("F"));
        s.save_draft("ielts1", &json!({"left": 10}));
        assert_eq!(s.exams_json()["exams"][0]["draft"], true);
        let r = s.submit_exam("ielts1", &json!({"parts": [0], "answers": given, "seconds": 300}), 5);
        assert_eq!((r["right"].as_u64(), r["total"].as_u64(), r["skipped"].as_u64()), (Some(11), Some(13), Some(1)));
        assert_eq!((&r["marks"]["1"], &r["marks"]["2"], &r["marks"]["8"]), (&json!(false), &json!(false), &json!(true)));
        assert!(r["marks"].get("20").is_none() && r["full"] == false);
        assert_eq!(s.exams_json()["exams"][0]["draft"], false);
        // Lưu rồi đọc lại vẫn xem được bài cũ.
        let back: State = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
        assert_eq!(back.exam_result("ielts1"), r);
    }

    #[test]
    fn typed_answers_need_the_exact_words() {
        let q = json!({"type": "text", "answer": ["official investigation", "investigation"]});
        assert!(correct(&q, "an Official investigation") && correct(&q, "Investigation"));
        assert!(!correct(&q, "") && !correct(&q, "investigations") && !correct(&q, "the"));
    }
}
