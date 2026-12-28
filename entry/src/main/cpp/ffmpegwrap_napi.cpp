#include <napi/native_api.h>
#include <string>
#include <vector>
#include <cstring>
#include <cstdint>

extern "C" {
typedef struct {
  const char *inputs[4];
  int input_count;
  const char *output;
  int audio_only;
  const char *audio_codec;
  int audio_bitrate;
  double start;
  double duration;
  const char *title;
} LdProcess;
char *ld_ffmpeg_probe(const char *path);
void ld_ffmpeg_free(void *p);
int ld_ffmpeg_process(const LdProcess *req, char **err_out);
void ld_ffmpeg_cancel(void);
int ld_ffmpeg_running(void);
void ld_ffmpeg_progress(int64_t *done_ms, int64_t *total_ms);
const char *ld_ffmpeg_version(void);
}

static std::string Str(napi_env env, napi_value v) {
  size_t n = 0;
  napi_get_value_string_utf8(env, v, nullptr, 0, &n);
  std::string s(n, '\0');
  napi_get_value_string_utf8(env, v, s.data(), n + 1, &n);
  s.resize(n);
  return s;
}

static bool GetProp(napi_env env, napi_value obj, const char *key, napi_value *out) {
  bool has = false;
  if (napi_has_named_property(env, obj, key, &has) != napi_ok || !has) return false;
  return napi_get_named_property(env, obj, key, out) == napi_ok;
}

static std::string OptStr(napi_env env, napi_value obj, const char *key, const char *def = "") {
  napi_value v;
  if (!GetProp(env, obj, key, &v)) return def;
  napi_valuetype t = napi_undefined;
  napi_typeof(env, v, &t);
  if (t != napi_string) return def;
  return Str(env, v);
}

static double OptNum(napi_env env, napi_value obj, const char *key, double def = 0) {
  napi_value v;
  if (!GetProp(env, obj, key, &v)) return def;
  napi_valuetype t = napi_undefined;
  napi_typeof(env, v, &t);
  if (t != napi_number) return def;
  double d = def;
  napi_get_value_double(env, v, &d);
  return d;
}

static bool OptBool(napi_env env, napi_value obj, const char *key) {
  napi_value v;
  if (!GetProp(env, obj, key, &v)) return false;
  napi_valuetype t = napi_undefined;
  napi_typeof(env, v, &t);
  if (t != napi_boolean) return false;
  bool b = false;
  napi_get_value_bool(env, v, &b);
  return b;
}

static napi_value MakeStr(napi_env env, const std::string &s) {
  napi_value out = nullptr;
  napi_create_string_utf8(env, s.c_str(), s.size(), &out);
  return out;
}

static napi_value Probe(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 1) return MakeStr(env, "{\"error\":\"missing path\"}");
  std::string path = Str(env, argv[0]);
  char *json = ld_ffmpeg_probe(path.c_str());
  if (!json) {
    const char *e = ld_ffmpeg_version();
    (void)e;
    return MakeStr(env, "{\"error\":\"probe_failed\"}");
  }
  napi_value out = MakeStr(env, json);
  ld_ffmpeg_free(json);
  return out;
}

static napi_value Version(napi_env env, napi_callback_info info) {
  return MakeStr(env, ld_ffmpeg_version());
}

static napi_value Progress(napi_env env, napi_callback_info info) {
  int64_t done = 0, total = 0;
  ld_ffmpeg_progress(&done, &total);
  napi_value obj = nullptr;
  napi_create_object(env, &obj);
  napi_value v = nullptr;
  napi_create_int64(env, done, &v);
  napi_set_named_property(env, obj, "doneMs", v);
  napi_create_int64(env, total, &v);
  napi_set_named_property(env, obj, "totalMs", v);
  napi_get_boolean(env, ld_ffmpeg_running() != 0, &v);
  napi_set_named_property(env, obj, "running", v);
  return obj;
}

static napi_value Cancel(napi_env env, napi_callback_info info) {
  ld_ffmpeg_cancel();
  napi_value v = nullptr;
  napi_get_boolean(env, true, &v);
  return v;
}

struct WorkData {
  napi_env env;
  napi_async_work work;
  napi_deferred deferred;
  std::vector<std::string> inputs;
  std::string output;
  bool audio_only = false;
  std::string audio_codec = "copy";
  int audio_bitrate = 0;
  double start = 0;
  double duration = 0;
  std::string title;
  int rc = 0;
  std::string error;
  int64_t done_ms = 0, total_ms = 0;
};

static void Execute(napi_env env, void *data) {
  WorkData *w = static_cast<WorkData *>(data);
  LdProcess req;
  memset(&req, 0, sizeof(req));
  for (size_t i = 0; i < w->inputs.size() && i < 4; i++) req.inputs[i] = w->inputs[i].c_str();
  req.input_count = static_cast<int>(w->inputs.size() > 4 ? 4 : w->inputs.size());
  req.output = w->output.c_str();
  req.audio_only = w->audio_only ? 1 : 0;
  req.audio_codec = w->audio_codec.c_str();
  req.audio_bitrate = w->audio_bitrate;
  req.start = w->start;
  req.duration = w->duration;
  req.title = w->title.c_str();
  char *err = nullptr;
  w->rc = ld_ffmpeg_process(&req, &err);
  if (err) {
    w->error = err;
    ld_ffmpeg_free(err);
  }
  ld_ffmpeg_progress(&w->done_ms, &w->total_ms);
}

static void Complete(napi_env env, napi_status status, void *data) {
  WorkData *w = static_cast<WorkData *>(data);
  napi_value result = nullptr;
  napi_create_object(env, &result);
  napi_value v = nullptr;
  napi_get_boolean(env, w->rc >= 0 && w->error.empty(), &v);
  napi_set_named_property(env, result, "ok", v);
  napi_set_named_property(env, result, "error", MakeStr(env, w->error));
  napi_set_named_property(env, result, "output", MakeStr(env, w->output));
  napi_create_int64(env, w->done_ms, &v);
  napi_set_named_property(env, result, "doneMs", v);
  napi_create_int64(env, w->total_ms, &v);
  napi_set_named_property(env, result, "totalMs", v);
  napi_resolve_deferred(env, w->deferred, result);
  napi_delete_async_work(env, w->work);
  delete w;
}

static napi_value Process(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  WorkData *w = new WorkData();
  w->env = env;
  napi_value promise = nullptr;
  napi_create_promise(env, &w->deferred, &promise);
  if (argc >= 1) {
    napi_value inputs;
    if (GetProp(env, argv[0], "inputs", &inputs)) {
      uint32_t len = 0;
      napi_get_array_length(env, inputs, &len);
      for (uint32_t i = 0; i < len && i < 4; i++) {
        napi_value item = nullptr;
        napi_get_element(env, inputs, i, &item);
        w->inputs.push_back(Str(env, item));
      }
    }
    w->output = OptStr(env, argv[0], "output");
    w->audio_only = OptBool(env, argv[0], "audioOnly");
    w->audio_codec = OptStr(env, argv[0], "audioCodec", "copy");
    w->audio_bitrate = static_cast<int>(OptNum(env, argv[0], "audioBitrate", 0));
    w->start = OptNum(env, argv[0], "start", 0);
    w->duration = OptNum(env, argv[0], "duration", 0);
    w->title = OptStr(env, argv[0], "title");
  }
  napi_value resourceName = MakeStr(env, "ffmpegProcess");
  napi_create_async_work(env, nullptr, resourceName, Execute, Complete, w, &w->work);
  napi_queue_async_work(env, w->work);
  return promise;
}

static napi_value InitModule(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"probe", nullptr, Probe, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"process", nullptr, Process, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"progress", nullptr, Progress, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"cancel", nullptr, Cancel, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"version", nullptr, Version, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

static napi_module g_module = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = InitModule,
    .nm_modname = "ffmpegwrap",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterFfmpegwrapModule(void) {
  napi_module_register(&g_module);
}
