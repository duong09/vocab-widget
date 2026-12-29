//! Đo cao độ giọng nói từ bản ghi 16 kHz: tự tương quan từng khung, rồi chọn đường đi trơn nhất để không nhảy quãng tám.

pub const RATE: usize = 16_000;
/// Mỗi khung cách nhau 10 ms.
pub const HOP: usize = 160;
const WINDOW: usize = 640;
/// Giọng người nói từ 65 tới 500 Hz.
const LAGS: std::ops::RangeInclusive<usize> = 32..=246;
const CANDIDATES: usize = 5;
/// Dưới mức tương đồng này thì coi là âm không rung.
const VOICED: f32 = 0.5;

/// Một khung 10 ms.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Frame {
    /// Cao độ theo nửa cung, so với 100 Hz. Trống khi cổ họng không rung.
    pub tone: Option<f32>,
    /// Độ to theo dB.
    pub level: f32,
}

/// Các chu kỳ có thể có của một khung, kèm mức tương đồng. Phần tử đầu luôn là "không rung".
fn candidates(x: &[f32]) -> Vec<(f32, f32)> {
    let mut out = vec![(0.0, VOICED)];
    let head = &x[..WINDOW];
    let e0: f32 = head.iter().map(|v| v * v).sum();
    if e0 < 1e-7 * WINDOW as f32 {
        return out;
    }
    let near: Vec<f32> = (LAGS.start() - 1..=LAGS.end() + 1)
        .map(|lag| {
            let tail = &x[lag..lag + WINDOW];
            let (dot, e) = head.iter().zip(tail).fold((0.0f32, 0.0f32), |(d, e), (a, b)| (d + a * b, e + b * b));
            dot / (e0 * e).sqrt().max(1e-9)
        })
        .collect();
    let mut peaks: Vec<(f32, f32)> = (1..near.len() - 1)
        .filter(|&i| near[i] > 0.3 && near[i] >= near[i - 1] && near[i] > near[i + 1])
        .map(|i| {
            let (a, b, c) = (near[i - 1], near[i], near[i + 1]);
            let bend = a - 2.0 * b + c;
            let shift = if bend.abs() < 1e-6 { 0.0 } else { 0.5 * (a - c) / bend };
            let lag = (i + LAGS.start() - 1) as f32 + shift;
            // Ưu tiên chu kỳ ngắn, vì gấp đôi chu kỳ thật cũng cho mức tương đồng cao.
            (12.0 * (RATE as f32 / lag / 100.0).log2(), b - 0.0006 * lag)
        })
        .collect();
    peaks.sort_by(|a, b| b.1.total_cmp(&a.1));
    peaks.truncate(CANDIDATES);
    out.extend(peaks);
    out
}

/// Cao độ và độ to của cả bản ghi.
pub fn track(audio: &[f32]) -> Vec<Frame> {
    let mean = audio.iter().sum::<f32>() / audio.len().max(1) as f32;
    let mut x: Vec<f32> = audio.iter().map(|v| v - mean).collect();
    x.resize(audio.len() + WINDOW + LAGS.end() + 1, 0.0);
    let count = audio.len() / HOP;
    let choices: Vec<Vec<(f32, f32)>> = (0..count).map(|i| candidates(&x[i * HOP..])).collect();
    // Viterbi: đổi giữa rung và không rung mất một ít, nhảy cao độ mất theo khoảng nhảy.
    let jump = |a: usize, b: usize, from: f32, to: f32| match (a == 0, b == 0) {
        (true, true) => 0.0,
        (true, false) | (false, true) => 0.12,
        _ => ((from - to).abs() * 0.04).min(0.6),
    };
    let mut back: Vec<Vec<usize>> = Vec::with_capacity(count);
    let mut score: Vec<f32> = Vec::new();
    for (i, now) in choices.iter().enumerate() {
        let mut next = Vec::with_capacity(now.len());
        let mut from = Vec::with_capacity(now.len());
        for (k, c) in now.iter().enumerate() {
            let best = score
                .iter()
                .enumerate()
                .map(|(j, s)| (j, s - jump(j, k, choices[i - 1][j].0, c.0)))
                .max_by(|a, b| a.1.total_cmp(&b.1))
                .unwrap_or((0, 0.0));
            next.push(best.1 + c.1);
            from.push(best.0);
        }
        score = next;
        back.push(from);
    }
    let mut at = score.iter().enumerate().max_by(|a, b| a.1.total_cmp(b.1)).map_or(0, |x| x.0);
    let mut out = Vec::with_capacity(count);
    for i in (0..count).rev() {
        let block = &x[i * HOP..i * HOP + WINDOW];
        let power = block.iter().map(|v| v * v).sum::<f32>() / WINDOW as f32;
        out.push(Frame { tone: (at > 0).then(|| choices[i][at].0), level: 10.0 * (power + 1e-10).log10() });
        at = back[i][at];
    }
    out.reverse();
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Tiếng rung có nhiều bội âm như giọng người, tần số đổi dần.
    fn voice(from: f32, to: f32, seconds: f32) -> Vec<f32> {
        let n = (seconds * RATE as f32) as usize;
        let mut phase = 0.0f32;
        (0..n)
            .map(|i| {
                phase += (from + (to - from) * i as f32 / n as f32) / RATE as f32;
                (1..6).map(|h| (phase * h as f32 * std::f32::consts::TAU).sin() / h as f32).sum::<f32>() * 0.1
            })
            .collect()
    }

    #[test]
    fn follows_low_and_high_voices() {
        for hz in [90.0f32, 140.0, 220.0, 380.0] {
            let want = 12.0 * (hz / 100.0).log2();
            let t = track(&voice(hz, hz, 0.5));
            let mid = &t[5..40];
            assert!(mid.iter().all(|f| f.tone.is_some_and(|x| (x - want).abs() < 0.5)), "{hz}: {mid:?}");
        }
    }

    #[test]
    fn hears_a_rising_voice() {
        let t = track(&voice(120.0, 180.0, 0.6));
        assert!(t[45].tone.unwrap() > t[8].tone.unwrap() + 4.0);
    }

    #[test]
    fn silence_and_noise_have_no_pitch() {
        assert!(track(&vec![0.0; 8000]).iter().all(|f| f.tone.is_none()));
        let mut seed = 1u32;
        let noise: Vec<f32> = (0..8000)
            .map(|_| {
                seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                (seed >> 16) as f32 / 65_536.0 - 0.5
            })
            .collect();
        let t = track(&noise);
        assert!(t.iter().filter(|f| f.tone.is_some()).count() < t.len() / 10);
        assert!(track(&[]).is_empty());
    }
}
