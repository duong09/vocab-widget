//! Đo mức khớp giữa bản ghi và từng âm cần đọc, từ xác suất của model nhận dạng âm (CTC).
//! Mỗi khung 20 ms có một hàng: xác suất log của 39 âm tiếng Anh Mỹ và của khoảng trống.

/// 39 âm theo ký hiệu ARPABET, thứ tự này dùng chung cho mọi bảng.
pub const PHONES: [&str; 39] = [
    "AA", "AE", "AH", "AO", "AW", "AY", "B", "CH", "D", "DH", "EH", "ER", "EY", "F", "G", "HH", "IH", "IY", "JH", "K",
    "L", "M", "N", "NG", "OW", "OY", "P", "R", "S", "SH", "T", "TH", "UH", "UW", "V", "W", "Y", "Z", "ZH",
];
const BLANK: usize = 39;
const COLS: usize = 40;
/// Số đặc trưng của mỗi âm.
pub const FEATURES: usize = 10;
const LOW: f32 = -1e9;

/// Những âm người Việt hay đọc thay cho âm này. Bộ chấm soi riêng các âm này, và chỉ nói "bạn đọc thành" với chúng.
fn confused(phone: &str) -> &'static [&'static str] {
    match phone {
        "TH" => &["T", "S", "F", "D"],
        "DH" => &["D", "Z", "T"],
        "T" => &["D", "K", "CH"],
        "D" => &["T", "DH"],
        "K" => &["G", "T"],
        "G" => &["K"],
        "P" => &["B", "F"],
        "B" => &["P", "V"],
        "F" => &["P", "V"],
        "V" => &["Y", "B", "F", "P", "W"],
        "S" => &["SH", "Z", "T", "TH"],
        "Z" => &["S", "JH", "Y"],
        "SH" => &["S", "CH"],
        "ZH" => &["Z", "JH", "S", "SH"],
        "CH" => &["T", "SH", "JH", "K"],
        "JH" => &["Z", "CH", "T", "Y"],
        "L" => &["N", "R", "UW", "OW"],
        "N" => &["L", "NG", "M"],
        "NG" => &["N", "M"],
        "M" => &["N"],
        "R" => &["L", "Z", "W"],
        "Y" => &["Z", "JH"],
        "W" => &["V"],
        "HH" => &["K"],
        "AE" => &["EH", "AA", "AH"],
        "EH" => &["AE", "EY"],
        "IH" => &["IY", "EH"],
        "IY" => &["IH"],
        "UH" => &["UW", "AH"],
        "UW" => &["UH"],
        "AH" => &["AA", "AO", "AE"],
        "AA" => &["AO", "AE", "AH"],
        "AO" => &["OW", "AA"],
        "ER" => &["AH", "AO", "EH"],
        "EY" => &["EH", "AE", "IH"],
        "OW" => &["AO", "AA", "UW"],
        "AY" => &["AE", "AA", "EY"],
        "AW" => &["AA", "AO", "OW"],
        "OY" => &["AO", "OW"],
        _ => &[],
    }
}

/// Số thứ tự trong `PHONES` của các âm dễ nhầm với âm `p`.
fn rivals(p: usize) -> impl Iterator<Item = usize> {
    confused(PHONES[p]).iter().filter_map(|n| PHONES.iter().position(|x| x == n))
}

/// Điều máy nghe được ở chỗ của một âm.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Heard {
    pub features: [f32; FEATURES],
    /// Khung đầu và khung cuối (không gồm).
    pub span: (usize, usize),
    /// Âm dễ nhầm khớp nhất với bản ghi, và phần nó hơn âm đúng.
    pub instead: Option<(usize, f32)>,
    /// Phần "không có âm này" hơn "có âm này".
    pub dropped: f32,
}

fn add(a: f32, b: f32) -> f32 {
    let (hi, lo) = if a > b { (a, b) } else { (b, a) };
    if lo <= LOW {
        hi
    } else {
        hi + (lo - hi).exp().ln_1p()
    }
}

/// Bảng xác suất log theo 39 âm và khoảng trống.
pub struct Frames {
    rows: Vec<[f32; COLS]>,
}

impl Frames {
    /// `logits`: đầu ra của model, `vocab` cột mỗi khung. `classes[i]`: các ký hiệu của model ứng với âm thứ `i`.
    pub fn new(logits: &[f32], vocab: usize, classes: &[Vec<usize>], blank: usize) -> Self {
        let rows = logits
            .chunks_exact(vocab)
            .map(|row| {
                let max = row.iter().copied().fold(f32::MIN, f32::max);
                let sum: f32 = row.iter().map(|x| (x - max).exp()).sum();
                let norm = max + sum.ln();
                let mut out = [LOW; COLS];
                for (i, tokens) in classes.iter().enumerate() {
                    out[i] = tokens.iter().fold(LOW, |a, &t| add(a, row[t] - norm)).max(-30.0);
                }
                out[BLANK] = (row[blank] - norm).max(-30.0);
                out
            })
            .collect();
        Frames { rows }
    }

    pub fn len(&self) -> usize {
        self.rows.len()
    }

    /// Số khung nghe ra âm, để biết có tiếng nói hay không.
    pub fn voiced(&self) -> usize {
        self.rows.iter().filter(|r| r[BLANK] < -0.7).count()
    }

    pub fn is_empty(&self) -> bool {
        self.rows.is_empty()
    }

    /// Khớp chuỗi âm vào các khung. Trả về khung đầu và khung cuối (không gồm) của từng âm.
    pub fn align(&self, phones: &[usize]) -> Option<Vec<(usize, usize)>> {
        let (n, t) = (phones.len(), self.rows.len());
        let states = 2 * n + 1;
        if n == 0 || t < n {
            return None;
        }
        let label = |s: usize| if s % 2 == 0 { BLANK } else { phones[s / 2] };
        let mut score = vec![LOW; states];
        score[0] = self.rows[0][BLANK];
        score[1] = self.rows[0][label(1)];
        let mut back = vec![0u8; t * states];
        for f in 1..t {
            let mut next = vec![LOW; states];
            for s in 0..states {
                let mut best = (score[s], 0u8);
                if s >= 1 && score[s - 1] > best.0 {
                    best = (score[s - 1], 1);
                }
                // Bỏ qua khoảng trống giữa hai âm khác nhau.
                if s >= 2 && s % 2 == 1 && phones[s / 2] != phones[s / 2 - 1] && score[s - 2] > best.0 {
                    best = (score[s - 2], 2);
                }
                if best.0 > LOW {
                    next[s] = best.0 + self.rows[f][label(s)];
                    back[f * states + s] = best.1;
                }
            }
            score = next;
        }
        let mut s = if score[states - 1] > score[states - 2] { states - 1 } else { states - 2 };
        if score[s] <= LOW {
            return None;
        }
        let mut spans = vec![(usize::MAX, 0usize); n];
        for f in (0..t).rev() {
            if s % 2 == 1 {
                let span = &mut spans[s / 2];
                span.0 = f;
                span.1 = span.1.max(f + 1);
            }
            s -= back[f * states + s] as usize;
        }
        spans.iter().all(|x| x.0 != usize::MAX).then_some(spans)
    }

    /// Log xác suất để các khung `from..to` phát ra đúng chuỗi âm.
    pub(crate) fn likelihood(&self, phones: &[usize], from: usize, to: usize) -> f32 {
        let states = 2 * phones.len() + 1;
        let label = |s: usize| if s % 2 == 0 { BLANK } else { phones[s / 2] };
        let mut score = vec![LOW; states];
        score[0] = self.rows[from][BLANK];
        if states > 1 {
            score[1] = self.rows[from][label(1)];
        }
        for row in &self.rows[from + 1..to] {
            for s in (0..states).rev() {
                let mut v = score[s];
                if s >= 1 {
                    v = add(v, score[s - 1]);
                }
                if s >= 2 && s % 2 == 1 && phones[s / 2] != phones[s / 2 - 1] {
                    v = add(v, score[s - 2]);
                }
                score[s] = if v <= LOW { LOW } else { v + row[label(s)] };
            }
        }
        if states > 1 {
            add(score[states - 1], score[states - 2])
        } else {
            score[0]
        }
    }

    /// Đặc trưng của từng âm, cùng khung đầu và cuối.
    pub fn features(&self, phones: &[usize]) -> Option<Vec<Heard>> {
        let spans = self.align(phones)?;
        let (n, t) = (phones.len(), self.rows.len());
        let peak = |c: usize, a: usize, b: usize| self.rows[a..b].iter().map(|r| r[c]).fold(LOW, f32::max);
        let mut out: Vec<Heard> = Vec::with_capacity(n);
        for i in 0..n {
            let (a, b) = spans[i];
            let p = phones[i];
            let margin: f32 =
                self.rows[a..b].iter().map(|r| r[p] - r.iter().copied().fold(LOW, f32::max)).sum::<f32>() / (b - a) as f32;
            let (wa, wb) = (a.saturating_sub(1), (b + 1).min(t));
            let rival = (0..BLANK).filter(|c| *c != p).map(|c| peak(c, wa, wb)).fold(LOW, f32::max);
            // So khả năng của chuỗi đúng với chuỗi thiếu âm này, và chuỗi có âm khác thay vào.
            let (left, right) = (i.saturating_sub(2), (i + 3).min(n));
            let (from, to) = (spans[left].0.saturating_sub(1), (spans[right - 1].1 + 1).min(t));
            let near = &phones[left..right];
            let at = i - left;
            let full = self.likelihood(near, from, to);
            let mut without = near.to_vec();
            without.remove(at);
            let dropped = self.likelihood(&without, from, to);
            let mut other = near.to_vec();
            let chance: Vec<f32> = (0..BLANK)
                .map(|q| {
                    other[at] = q;
                    if q == p { LOW } else { self.likelihood(&other, from, to) }
                })
                .collect();
            let swapped = chance.iter().copied().fold(LOW, f32::max);
            let instead = rivals(p).map(|q| (q, chance[q] - full)).max_by(|a, b| a.1.total_cmp(&b.1));
            let clip = |x: f32| x.clamp(-15.0, 15.0);
            out.push(Heard {
                features: [
                    clip(margin),
                    clip(peak(p, a, b)),
                    clip(peak(p, wa, wb) - rival),
                    clip(full - dropped),
                    clip(full - swapped),
                    ((b - a) as f32).ln(),
                    clip(peak(p, a.saturating_sub(3), (b + 3).min(t))),
                    0.0,
                    clip(-instead.map_or(LOW, |x| x.1)),
                    clip(full - dropped.max(swapped)),
                ],
                span: (a, b),
                instead,
                dropped: dropped - full,
            });
        }
        // Âm hai bên bị đọc sai thường kéo theo âm này.
        for i in 0..n {
            let around: Vec<f32> =
                [i.checked_sub(1), (i + 1 < n).then_some(i + 1)].into_iter().flatten().map(|k| out[k].features[4]).collect();
            out[i].features[7] = around.iter().sum::<f32>() / around.len().max(1) as f32;
        }
        Some(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Tạo bản ghi giả: mỗi mục là một âm giữ trong ba khung, `None` là im lặng.
    fn fake(sounds: &[Option<usize>]) -> Frames {
        let classes: Vec<Vec<usize>> = (0..39).map(|i| vec![i + 1]).collect();
        let mut logits = Vec::new();
        for s in sounds {
            for _ in 0..3 {
                let mut row = vec![0.0f32; 40];
                row[s.map_or(0, |x| x + 1)] = 9.0;
                logits.extend(row);
            }
        }
        Frames::new(&logits, 40, &classes, 0)
    }

    #[test]
    fn aligns_in_order() {
        let f = fake(&[None, Some(3), Some(8), None, Some(8)]);
        assert_eq!(f.align(&[3, 8, 8]), Some(vec![(3, 6), (6, 9), (12, 15)]));
        assert_eq!(f.align(&[]), None);
    }

    #[test]
    fn wrong_sound_scores_lower_than_right_sound() {
        let f = fake(&[None, Some(3), Some(10), Some(8), None]);
        let right = f.features(&[3, 10, 8]).unwrap();
        let wrong = f.features(&[3, 11, 8]).unwrap();
        for k in [0, 1, 2, 4, 6] {
            assert!(right[1].features[k] > wrong[1].features[k] + 2.0, "đặc trưng {k}");
        }
        assert!(right.iter().all(|r| r.features.iter().all(|x| x.is_finite())));
    }

    #[test]
    fn names_the_sound_that_was_said_instead() {
        let at = |n: &str| PHONES.iter().position(|p| *p == n).unwrap();
        let f = fake(&[None, Some(at("T")), Some(at("IH")), Some(at("NG")), None]);
        let r = f.features(&[at("TH"), at("IH"), at("NG")]).unwrap();
        let (said, by) = r[0].instead.unwrap();
        assert!(said == at("T") && by > 2.0 && r[1].instead.unwrap().1 < 0.0);
    }

    #[test]
    fn every_confusion_is_a_real_sound() {
        for p in PHONES {
            assert!(!confused(p).is_empty() && confused(p).iter().all(|q| PHONES.contains(q) && *q != p), "{p}");
        }
    }

    #[test]
    fn missing_sound_is_noticed() {
        let f = fake(&[None, Some(3), Some(8), None]);
        let r = f.features(&[3, 20, 8]).unwrap();
        assert!(r[1].dropped > 0.0 && r[0].dropped < 0.0);
    }
}
