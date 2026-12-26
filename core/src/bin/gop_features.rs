//! Công cụ đo độ chính xác: đọc xác suất của model từ stdin, trả đặc trưng từng âm ra stdout.
//! Chỉ chạy trên máy build, không nằm trong app.

use std::io::{self, Read, Write};
use vocab_core::gop::{Frames, FEATURES};

fn number(r: &mut impl Read) -> Option<usize> {
    let mut b = [0u8; 4];
    r.read_exact(&mut b).ok()?;
    Some(u32::from_le_bytes(b) as usize)
}

fn main() -> io::Result<()> {
    let mut r = io::BufReader::new(io::stdin().lock());
    let mut w = io::BufWriter::new(io::stdout().lock());
    let vocab = number(&mut r).expect("số ký hiệu");
    let blank = number(&mut r).expect("khoảng trống");
    let classes: Vec<Vec<usize>> = (0..39)
        .map(|_| {
            let n = number(&mut r).expect("bảng âm");
            (0..n).map(|_| number(&mut r).expect("bảng âm")).collect()
        })
        .collect();
    while let Some(frames) = number(&mut r) {
        let n = number(&mut r).expect("số âm");
        let phones: Vec<usize> = (0..n).map(|_| number(&mut r).expect("âm")).collect();
        let mut bytes = vec![0u8; frames * vocab * 4];
        r.read_exact(&mut bytes)?;
        let logits: Vec<f32> = bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect();
        let found = Frames::new(&logits, vocab, &classes, blank).features(&phones);
        w.write_all(&(found.as_ref().map_or(0, Vec::len) as u32).to_le_bytes())?;
        for (values, (a, b)) in found.into_iter().flatten() {
            debug_assert_eq!(values.len(), FEATURES);
            for v in values.into_iter().chain([a as f32, b as f32]) {
                w.write_all(&v.to_le_bytes())?;
            }
        }
        w.flush()?;
    }
    Ok(())
}
