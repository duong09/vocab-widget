// Chạy model âm bằng ONNX Runtime. Mọi hàm trả NULL hoặc 0 khi lỗi.
void *phones_open(const char *path);
// `hidden` và `logits` phải trả lại bằng phones_free.
int phones_run(void *session, const float *audio, long count, float **logits, float **hidden, long *frames, long *vocab, long *dim);
void phones_free(float *p);
