//! Lời khuyên sửa từng âm cho người Việt, dùng khi luyện nói cả câu.

/// Âm nằm cuối từ hay bị người Việt nuốt mất, nên có lời riêng.
const FINALS: [(&str, &str); 19] = [
    ("t", "Đừng bỏ âm cuối. Chạm lưỡi sau răng trên rồi bật nhẹ “t”."),
    ("d", "Đừng bỏ âm cuối. Chạm lưỡi như “đ” rồi thả ra thật nhẹ."),
    ("k", "Đừng bỏ âm cuối. Bật nhẹ hơi “k” ở cuống lưỡi."),
    ("ɡ", "Đừng bỏ âm cuối. Chặn hơi ở cuống lưỡi, cổ họng vẫn rung."),
    ("p", "Đừng bỏ âm cuối. Mím môi rồi bật nhẹ hơi ra."),
    ("b", "Đừng bỏ âm cuối. Mím môi, cổ họng rung rồi mới mở."),
    ("s", "Đừng bỏ âm cuối. Kéo hơi “xì” nhẹ, cổ họng không rung."),
    ("z", "Đừng bỏ âm cuối. Kéo hơi như “xì” nhưng cổ họng rung."),
    ("v", "Đừng bỏ âm cuối. Răng trên chạm môi dưới, cổ họng rung."),
    ("f", "Đừng bỏ âm cuối. Răng trên chạm môi dưới rồi thổi hơi."),
    ("θ", "Đặt đầu lưỡi giữa hai hàm răng rồi thổi hơi ở cuối từ."),
    ("ð", "Đặt đầu lưỡi giữa hai hàm răng, cổ họng rung ở cuối từ."),
    ("ʃ", "Chu môi, đẩy hơi như bảo ai đó giữ im lặng: “suỵt”."),
    ("ʒ", "Chu môi, đẩy hơi như “suỵt” nhưng cổ họng rung."),
    ("tʃ", "Chạm lưỡi rồi bật mạnh như “ch” kèm hơi gió ở cuối từ."),
    ("dʒ", "Chạm lưỡi rồi bật như “ch” ở cuối từ, cổ họng rung."),
    ("l", "Kết thúc bằng đầu lưỡi chạm sau răng trên, đừng đổi thành “n” hay “u”."),
    ("m", "Mím hẳn môi lại ở cuối từ."),
    ("n", "Kết thúc bằng đầu lưỡi chạm sau răng trên."),
];

const SOUNDS: [(&str, &str); 41] = [
    ("tʃ", "Chạm lưỡi rồi bật mạnh như “ch” kèm hơi gió."),
    ("dʒ", "Chạm lưỡi rồi bật như “ch” nhưng cổ họng rung."),
    ("eɪ", "Đọc “ê” rồi trượt nhanh sang “i”."),
    ("aɪ", "Mở miệng đọc “a” rồi trượt sang “i”."),
    ("aʊ", "Mở miệng đọc “a” rồi tròn môi sang “u”."),
    ("ɔɪ", "Đọc “o” rồi trượt sang “i”."),
    ("oʊ", "Đọc “ô” rồi khép môi dần sang “u”."),
    ("ɑ", "Mở miệng rộng như “a”, giữ hơi dài hơn."),
    ("æ", "Kéo miệng sang hai bên, đọc giữa “a” và “e”."),
    ("ʌ", "Đọc ngắn, giữa “ă” và “ơ”, miệng thả lỏng."),
    ("ə", "Đọc thật nhẹ và ngắn như “ơ”."),
    ("ɔ", "Tròn môi, đọc như “o” và giữ hơi dài hơn."),
    ("ɛ", "Đọc như “e”, ngắn và gọn."),
    ("ɝ", "Đọc “ơ” rồi cong lưỡi lên, không chạm vòm miệng."),
    ("ɚ", "Đọc “ơ” thật nhẹ rồi cong lưỡi lên."),
    ("ɪ", "Đọc ngắn, giữa “i” và “ê”, miệng thả lỏng."),
    ("i", "Kéo miệng sang hai bên, đọc “i” dài."),
    ("ʊ", "Đọc ngắn, giữa “u” và “ơ”, môi hơi tròn."),
    ("u", "Chu môi, đọc “u” dài."),
    ("b", "Mím môi rồi bật ra, cổ họng rung."),
    ("d", "Chạm lưỡi sau răng trên rồi bật ra, cổ họng rung."),
    ("ð", "Đặt đầu lưỡi giữa hai hàm răng, cổ họng rung. Đừng đọc thành “d”."),
    ("f", "Răng trên chạm môi dưới rồi thổi hơi."),
    ("ɡ", "Chặn hơi ở cuống lưỡi rồi bật ra, cổ họng rung."),
    ("h", "Thổi hơi nhẹ từ cổ họng."),
    ("k", "Bật mạnh hơi ở cuống lưỡi."),
    ("l", "Đầu lưỡi chạm sau răng trên, giữ một chút rồi thả."),
    ("m", "Mím môi, đẩy hơi qua mũi."),
    ("n", "Đầu lưỡi chạm sau răng trên, đẩy hơi qua mũi."),
    ("ŋ", "Đọc như “ng”, đừng thêm “g” ở cuối."),
    ("p", "Mím môi rồi bật mạnh hơi ra. Đừng đọc thành “b”."),
    ("r", "Cong lưỡi, hơi tròn môi, lưỡi không chạm vòm miệng."),
    ("s", "Đẩy hơi “xì” qua kẽ răng, cổ họng không rung."),
    ("ʃ", "Chu môi, đẩy hơi như “suỵt”."),
    ("t", "Chạm lưỡi sau răng trên rồi bật mạnh hơi ra."),
    ("θ", "Đặt đầu lưỡi giữa hai hàm răng rồi thổi hơi. Đừng đọc thành “th” hay “t”."),
    ("v", "Răng trên chạm môi dưới, cổ họng rung."),
    ("w", "Chu môi tròn rồi mở nhanh ra."),
    ("j", "Đọc “i” thật nhanh rồi lướt sang âm sau."),
    ("z", "Đẩy hơi như “xì” nhưng cổ họng rung."),
    ("ʒ", "Rung cổ họng, môi hơi tròn, giữ hơi dài một chút."),
];

/// `last` là âm nằm cuối từ.
pub fn tip(ipa: &str, last: bool) -> &'static str {
    let find = |table: &[(&str, &'static str)]| table.iter().find(|(s, _)| *s == ipa).map(|(_, t)| *t);
    last.then(|| find(&FINALS)).flatten().or_else(|| find(&SOUNDS)).unwrap_or("Nghe lại câu mẫu rồi đọc chậm từ này.")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn final_sounds_get_their_own_advice() {
        assert_ne!(tip("t", true), tip("t", false));
        assert_eq!(tip("ŋ", true), tip("ŋ", false));
    }

    #[test]
    fn every_tip_fits_two_lines() {
        for (s, t) in FINALS.iter().chain(&SOUNDS) {
            assert!(t.chars().count() <= 80, "{s}: {t}");
        }
    }
}
