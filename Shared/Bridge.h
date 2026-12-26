// Hai hàm của lõi Rust (core/src/lib.rs).
char *vocab_call(const char *input);
void vocab_free(char *p);
// Chấm cụm `id` từ hai đầu ra của model âm, mỗi khung một hàng.
char *vocab_grade(const char *id, const float *logits, long frames, long vocab, const float *hidden, long dim);
