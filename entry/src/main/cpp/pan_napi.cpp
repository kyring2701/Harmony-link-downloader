#include <napi/native_api.h>

#include <dlfcn.h>

#include <cstdlib>
#include <mutex>
#include <string>

namespace {

using InitFn = char* (*)(const char*, const char*, const char*);
using InvokeFn = char* (*)(const char*);
using PollFn = char* (*)();
using FreeFn = void (*)(char*);

struct PanApi {
  void* handle = nullptr;
  InitFn init = nullptr;
  InvokeFn invoke = nullptr;
  PollFn poll = nullptr;
  PollFn shutdown = nullptr;
  FreeFn free_fn = nullptr;
};

std::mutex g_mu;
PanApi g_api;

std::string GetArg(napi_env env, napi_value value) {
  size_t n = 0;
  napi_get_value_string_utf8(env, value, nullptr, 0, &n);
  std::string out(n + 1, '\0');
  napi_get_value_string_utf8(env, value, out.data(), n + 1, &n);
  out.resize(n);
  return out;
}

template <typename Fn>
bool Sym(void* handle, const char* name, Fn& out, std::string& missing) {
  void* p = dlsym(handle, name);
  if (!p) {
    if (!missing.empty()) missing += ",";
    missing += name;
    return false;
  }
  out = reinterpret_cast<Fn>(p);
  return true;
}

bool LoadPan(std::string& error) {
  if (g_api.handle != nullptr) return true;
  Dl_info dli{};
  std::string dir;
  if (dladdr(reinterpret_cast<void*>(&LoadPan), &dli) && dli.dli_fname) {
    std::string self = dli.dli_fname;
    const size_t pos = self.rfind('/');
    if (pos != std::string::npos) dir = self.substr(0, pos);
  }
  std::string primary = dir.empty() ? "libpanengine.so" : (dir + "/libpanengine.so");
  void* handle = dlopen(primary.c_str(), RTLD_NOW | RTLD_LOCAL);
  if (!handle && !dir.empty()) {
    handle = dlopen("libpanengine.so", RTLD_NOW | RTLD_LOCAL);
  }
  if (!handle) {
    const char* e = dlerror();
    error = std::string("dlopen libpanengine.so failed: ") + (e ? e : "<null dlerror>");
    return false;
  }
  std::string missing;
  PanApi api;
  api.handle = handle;
  bool ok = true;
  ok &= Sym(handle, "PanInit", api.init, missing);
  ok &= Sym(handle, "PanInvoke", api.invoke, missing);
  ok &= Sym(handle, "PanPollEvents", api.poll, missing);
  ok &= Sym(handle, "PanShutdown", api.shutdown, missing);
  ok &= Sym(handle, "PanFree", api.free_fn, missing);
  if (!ok) {
    dlclose(handle);
    error = "missing libpanengine symbols: " + missing;
    return false;
  }
  g_api = api;
  return true;
}

std::string Take(char* p) {
  if (!p) return "";
  std::string s(p);
  if (g_api.free_fn) g_api.free_fn(p);
  return s;
}

napi_value StringValue(napi_env env, const std::string& s) {
  napi_value out = nullptr;
  napi_create_string_utf8(env, s.c_str(), s.size(), &out);
  return out;
}

napi_value InitNapi(napi_env env, napi_callback_info info) {
  size_t argc = 4;
  napi_value argv[4] = {nullptr, nullptr, nullptr, nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 3) return StringValue(env, "init requires dataDir, downloadDir, appVersion");
  std::string data = GetArg(env, argv[0]);
  std::string download = GetArg(env, argv[1]);
  std::string version = GetArg(env, argv[2]);
  std::string accountKey = argc >= 4 ? GetArg(env, argv[3]) : "";
  std::lock_guard<std::mutex> lock(g_mu);
  std::string err;
  if (!LoadPan(err)) return StringValue(env, err);
  if (!accountKey.empty()) {
    setenv("PAN_ENGINE_KEY", accountKey.c_str(), 1);
  }
  std::string result = Take(g_api.init(data.c_str(), download.c_str(), version.c_str()));
  if (!accountKey.empty()) {
    unsetenv("PAN_ENGINE_KEY");
  }
  return StringValue(env, result);
}

napi_value InvokeNapi(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 1) return StringValue(env, "invoke requires request JSON");
  std::string req = GetArg(env, argv[0]);
  std::lock_guard<std::mutex> lock(g_mu);
  if (g_api.invoke == nullptr) return StringValue(env, "pan engine not initialized");
  return StringValue(env, Take(g_api.invoke(req.c_str())));
}

napi_value PollEventsNapi(napi_env env, napi_callback_info info) {
  std::lock_guard<std::mutex> lock(g_mu);
  if (g_api.poll == nullptr) return StringValue(env, "");
  return StringValue(env, Take(g_api.poll()));
}

napi_value ShutdownNapi(napi_env env, napi_callback_info info) {
  std::lock_guard<std::mutex> lock(g_mu);
  if (g_api.shutdown == nullptr) return StringValue(env, "");
  return StringValue(env, Take(g_api.shutdown()));
}

napi_value Init(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"init", nullptr, InitNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"invoke", nullptr, InvokeNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"pollEvents", nullptr, PollEventsNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"shutdown", nullptr, ShutdownNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

}  // namespace

static napi_module g_pan_module = {
    1,
    0,
    nullptr,
    Init,
    "panbridge",
    nullptr,
};

extern "C" __attribute__((constructor)) void RegisterPanModule(void) {
  napi_module_register(&g_pan_module);
}
