// Hai hàm của lõi Rust (core/src/lib.rs).
char *vocab_call(const char *input);
void vocab_free(char *p);
// Chấm một cụm hoặc câu từ hai đầu ra của model âm, mỗi khung một hàng. `ipa` lấy từ lệnh `said` hoặc `talk_try`.
// `audio` là bản ghi 16 kHz đã đưa vào model. `sample` là kết quả của `vocab_melody`, hoặc NULL thì chỉ chấm âm.
char *vocab_grade_text(const char *text, const char *ipa, const float *logits, long frames, long vocab, const float *hidden, long dim,
                       const float *audio, long count, const char *sample);
// Đo cách nhấn nhá của giọng mẫu. Trả về JSON, hoặc "null" khi không đo được.
char *vocab_melody(const char *text, const char *ipa, const float *logits, long frames, long vocab, const float *audio, long count);
