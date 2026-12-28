// Hai hàm của lõi Rust (core/src/lib.rs).
char *vocab_call(const char *input);
void vocab_free(char *p);
// Chấm cụm `id`, hoặc câu ví dụ của nó khi `sentence` khác 0, từ hai đầu ra của model âm, mỗi khung một hàng.
char *vocab_grade(const char *id, int sentence, const float *logits, long frames, long vocab, const float *hidden, long dim);
// Như trên nhưng chấm một câu bất kỳ. `ipa` lấy từ lệnh `talk_try`.
char *vocab_grade_text(const char *text, const char *ipa, const float *logits, long frames, long vocab, const float *hidden, long dim);
