#include "Phones.h"
#include <math.h>
#include <onnxruntime/onnxruntime_c_api.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const OrtApi *api;
static OrtEnv *env;

// Trả về 1 khi có lỗi, và bỏ thông báo sau khi ghi ra nhật ký.
static int failed(OrtStatus *s) {
    if (!s) return 0;
    fprintf(stderr, "onnxruntime: %s\n", api->GetErrorMessage(s));
    api->ReleaseStatus(s);
    return 1;
}

void *phones_open(const char *path) {
    if (!api) api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!api) return NULL;
    if (!env && failed(api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "vocab", &env))) return NULL;
    OrtSessionOptions *options = NULL;
    OrtSession *session = NULL;
    if (failed(api->CreateSessionOptions(&options))) return NULL;
    int bad = failed(api->SetIntraOpNumThreads(options, 2)) || failed(api->CreateSession(env, path, options, &session));
    api->ReleaseSessionOptions(options);
    return bad ? NULL : session;
}

// Chép một đầu ra dạng (1, khung, cột).
static float *copy(const OrtValue *v, long *frames, long *cols) {
    OrtTensorTypeAndShapeInfo *info = NULL;
    int64_t dims[3] = {0, 0, 0};
    size_t rank = 0;
    float *data = NULL, *out = NULL;
    if (failed(api->GetTensorTypeAndShape(v, &info))) return NULL;
    int bad = failed(api->GetDimensionsCount(info, &rank)) || rank != 3 || failed(api->GetDimensions(info, dims, 3));
    api->ReleaseTensorTypeAndShapeInfo(info);
    if (bad || failed(api->GetTensorMutableData((OrtValue *)v, (void **)&data))) return NULL;
    size_t bytes = (size_t)(dims[1] * dims[2]) * sizeof(float);
    out = malloc(bytes);
    if (out) memcpy(out, data, bytes);
    *frames = dims[1];
    *cols = dims[2];
    return out;
}

int phones_run(void *session, const float *audio, long count, float **logits, float **hidden, long *frames, long *vocab, long *dim) {
    *logits = *hidden = NULL;
    if (!session || count < 1600) return 0;
    // Model cần âm thanh có trung bình 0 và độ lệch 1.
    float *x = malloc((size_t)count * sizeof(float));
    if (!x) return 0;
    double sum = 0, square = 0;
    for (long i = 0; i < count; i++) sum += audio[i];
    double mean = sum / count;
    for (long i = 0; i < count; i++) square += (audio[i] - mean) * (audio[i] - mean);
    double scale = 1 / (sqrt(square / count) + 1e-7);
    for (long i = 0; i < count; i++) x[i] = (float)((audio[i] - mean) * scale);

    OrtMemoryInfo *memory = NULL;
    OrtValue *input = NULL, *outputs[2] = {NULL, NULL};
    const char *in[] = {"input_values"}, *out[] = {"logits", "hidden20"};
    int64_t shape[2] = {1, count};
    long same = 0;
    int ok = !failed(api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memory))
        && !failed(api->CreateTensorWithDataAsOrtValue(memory, x, (size_t)count * sizeof(float), shape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &input))
        && !failed(api->Run(session, NULL, in, (const OrtValue *const *)&input, 1, out, 2, outputs))
        && (*logits = copy(outputs[0], frames, vocab)) && (*hidden = copy(outputs[1], &same, dim)) && same == *frames;
    for (int i = 0; i < 2; i++) if (outputs[i]) api->ReleaseValue(outputs[i]);
    if (input) api->ReleaseValue(input);
    if (memory) api->ReleaseMemoryInfo(memory);
    free(x);
    if (!ok) {
        free(*logits);
        free(*hidden);
        *logits = *hidden = NULL;
    }
    return ok;
}

void phones_free(float *p) { free(p); }

void phones_close(void *session) {
    if (session) api->ReleaseSession(session);
}

float *speech_run(void *session, const long long *codes, long count, const float *style, float speed, long *length) {
    if (!session) return NULL;
    OrtMemoryInfo *memory = NULL;
    OrtValue *inputs[3] = {NULL, NULL, NULL}, *output = NULL;
    OrtTensorTypeAndShapeInfo *info = NULL;
    const char *in[] = {"input_ids", "style", "speed"}, *out[] = {"waveform"};
    int64_t a[2] = {1, count}, b[2] = {1, 256}, c[1] = {1};
    float *data = NULL, *copied = NULL;
    size_t size = 0;
    int ok = !failed(api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memory))
        && !failed(api->CreateTensorWithDataAsOrtValue(memory, (void *)codes, (size_t)count * sizeof(long long), a, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &inputs[0]))
        && !failed(api->CreateTensorWithDataAsOrtValue(memory, (void *)style, 256 * sizeof(float), b, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &inputs[1]))
        && !failed(api->CreateTensorWithDataAsOrtValue(memory, &speed, sizeof(float), c, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &inputs[2]))
        && !failed(api->Run(session, NULL, in, (const OrtValue *const *)inputs, 3, out, 1, &output))
        && !failed(api->GetTensorTypeAndShape(output, &info))
        && !failed(api->GetTensorShapeElementCount(info, &size))
        && !failed(api->GetTensorMutableData(output, (void **)&data));
    if (ok && size && (copied = malloc(size * sizeof(float)))) {
        memcpy(copied, data, size * sizeof(float));
        *length = (long)size;
    }
    if (info) api->ReleaseTensorTypeAndShapeInfo(info);
    for (int i = 0; i < 3; i++) if (inputs[i]) api->ReleaseValue(inputs[i]);
    if (output) api->ReleaseValue(output);
    if (memory) api->ReleaseMemoryInfo(memory);
    return copied;
}
