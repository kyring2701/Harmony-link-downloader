#include <napi/native_api.h>
#include <hilog/log.h>

#include <dlfcn.h>
#include <unistd.h>

#include <atomic>
#include <chrono>
#include <cstring>
#include <fstream>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace {

using VersionFn = char* (*)();
using AddFn = int (*)(int, int);
using EchoFn = char* (*)(const char*);
using FreeFn = void (*)(char*);
using CounterFn = long long (*)(long long);
using CounterResetFn = void (*)();
using GoroutinesFn = char* (*)(int, int);
using HTTPFn = char* (*)(const char*);
using FileFn = char* (*)(const char*, const char*);
using DetectFn = char* (*)(const char*);

struct GoApi {
  void* handle = nullptr;
  VersionFn version = nullptr;
  AddFn add = nullptr;
  EchoFn echo = nullptr;
  FreeFn free_fn = nullptr;
  CounterFn counter = nullptr;
  CounterResetFn counter_reset = nullptr;
  GoroutinesFn goroutines = nullptr;
  HTTPFn http = nullptr;
  FileFn file = nullptr;
  DetectFn detect = nullptr;
};

std::mutex g_mu;
GoApi g_api;

std::string GetArg(napi_env env, napi_value value) {
  size_t n = 0;
  napi_get_value_string_utf8(env, value, nullptr, 0, &n);
  std::string out(n + 1, '\0');
  napi_get_value_string_utf8(env, value, out.data(), n + 1, &n);
  out.resize(n);
  return out;
}

long ReadRssKiB() {
  std::ifstream f("/proc/self/statm");
  long size_pages = 0;
  long rss_pages = 0;
  f >> size_pages >> rss_pages;
  const long page = sysconf(_SC_PAGESIZE);
  return (page > 0) ? rss_pages * (page / 1024) : -1;
}

bool HasOK(const std::string& json) {
  return json.find("\"ok\":true") != std::string::npos;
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

std::string RunProbe(const std::string& io_path, bool& all_ok) {
  std::ostringstream o;
  std::vector<std::string> failed;
  auto check = [&](bool ok, const char* name) {
    if (!ok) failed.push_back(name);
  };

  Dl_info dli{};
  std::string dir;
  if (dladdr(reinterpret_cast<void*>(&RunProbe), &dli) && dli.dli_fname) {
    std::string self = dli.dli_fname;
    const size_t pos = self.rfind('/');
    if (pos != std::string::npos) dir = self.substr(0, pos);
  }
  std::string lib_path = dir.empty() ? "libgoohosprobe.so" : (dir + "/libgoohosprobe.so");
  o << "SELF_DIR=" << dir << "\n";
  o << "DLOPEN_PATH=" << lib_path << "\n";

  void* handle = dlopen(lib_path.c_str(), RTLD_NOW | RTLD_LOCAL);
  if (!handle && dir.empty()) {
    handle = dlopen("libgoohosprobe.so", RTLD_NOW | RTLD_LOCAL);
  }
  if (!handle) {
    const char* e = dlerror();
    o << "LOAD=FAIL dlopen_error=" << (e ? e : "<null dlerror>") << "\n";
    o << "PROBE_RESULT=FAIL failed_checks=dlopen\n";
    all_ok = false;
    return o.str();
  }

  std::string missing;
  bool syms = true;
  syms &= Sym(handle, "GoProbeVersion", g_api.version, missing);
  syms &= Sym(handle, "GoProbeAdd", g_api.add, missing);
  syms &= Sym(handle, "GoProbeEcho", g_api.echo, missing);
  syms &= Sym(handle, "GoProbeFree", g_api.free_fn, missing);
  syms &= Sym(handle, "GoProbeCounter", g_api.counter, missing);
  syms &= Sym(handle, "GoProbeCounterReset", g_api.counter_reset, missing);
  syms &= Sym(handle, "GoProbeGoroutines", g_api.goroutines, missing);
  syms &= Sym(handle, "GoProbeHTTP", g_api.http, missing);
  syms &= Sym(handle, "GoProbeFile", g_api.file, missing);
  syms &= Sym(handle, "GoProbeDetect", g_api.detect, missing);
  g_api.handle = handle;
  if (!syms) {
    o << "LOAD=FAIL missing_symbols=" << missing << "\n";
    o << "PROBE_RESULT=FAIL failed_checks=dlsym\n";
    all_ok = false;
    return o.str();
  }
  o << "LOAD=OK\n";

  auto take = [&](char* p) {
    std::string s = p ? p : "<null>";
    if (p) g_api.free_fn(p);
    return s;
  };

  char* ver = g_api.version();
  o << "VERSION=" << (ver ? ver : "<null>") << "\n";
  if (ver) g_api.free_fn(ver);

  bool add_ok = true;
  for (int i = 0; i < 1000; ++i) add_ok &= (g_api.add(i, 7) == i + 7);
  o << "ADD=" << (add_ok ? "OK calls=1000" : "FAIL") << "\n";
  check(add_ok, "add");

  const std::string text = "Hello 鸿蒙 Go 🌐 2026";
  std::string echo = take(g_api.echo(text.c_str()));
  const bool echo_ok = echo == text;
  o << "ECHO=" << (echo_ok ? "OK" : "FAIL") << " bytes=" << echo.size()
    << " value=" << echo << "\n";
  check(echo_ok, "echo");

  const long rss_before = ReadRssKiB();
  bool free_ok = true;
  const std::string payload(2048, 'x');
  for (int i = 0; i < 5000; ++i) {
    std::string got = take(g_api.echo(payload.c_str()));
    if (got.size() != payload.size() || got != payload) {
      free_ok = false;
      break;
    }
  }
  const long rss_after = ReadRssKiB();
  o << "FREE=" << (free_ok ? "OK" : "FAIL") << " iterations=5000 bytesPerCall=2048"
    << " rssBeforeKiB=" << rss_before << " rssAfterKiB=" << rss_after << "\n";
  check(free_ok, "free");

  bool repeat_ok = true;
  for (int i = 0; i < 1000; ++i) repeat_ok &= (g_api.add(i, i) == 2 * i);
  o << "REPEAT=" << (repeat_ok ? "OK calls=1000" : "FAIL") << "\n";
  check(repeat_ok, "repeat");

  g_api.counter_reset();
  std::atomic<bool> threads_ok{true};
  std::atomic<long long> thread_echoes{0};
  std::vector<std::thread> threads;
  for (int t = 0; t < 4; ++t) {
    threads.emplace_back([&]() {
      for (int i = 0; i < 500; ++i) {
        if (g_api.counter(1) <= 0) threads_ok = false;
        std::string value = take(g_api.echo("thread-鸿蒙-Go"));
        if (value != "thread-鸿蒙-Go") threads_ok = false;
        else thread_echoes.fetch_add(1);
      }
    });
  }
  for (auto& t : threads) t.join();
  const long long total = g_api.counter(0);
  const bool foreign_threads_ok = threads_ok && total == 2000 && thread_echoes == 2000;
  o << "CXX_THREADS=" << (foreign_threads_ok ? "OK" : "FAIL")
    << " threads=4 calls=2000 total=" << total << " echoCalls=" << thread_echoes << "\n";
  check(foreign_threads_ok, "cxx_threads");

  std::string goroutines = take(g_api.goroutines(8, 2000));
  const bool goroutines_ok = HasOK(goroutines) && goroutines.find("\"total\":16000") != std::string::npos;
  o << "GOROUTINES=" << (goroutines_ok ? "OK " : "FAIL ") << goroutines << "\n";
  check(goroutines_ok, "goroutines");

  bool http_ok = false;
  for (const char* url : {"https://example.com/", "https://www.baidu.com/"}) {
    std::string body = take(g_api.http(url));
    o << "HTTP_ATTEMPT=" << body << "\n";
    if (HasOK(body)) {
      http_ok = true;
      o << "HTTP=OK url=" << url << "\n";
      break;
    }
  }
  if (!http_ok) o << "HTTP=FAIL\n";
  check(http_ok, "http");

  std::string file = take(g_api.file(io_path.c_str(), "鸿蒙 Go 文件读写验证\nline 2\n"));
  const bool file_ok = HasOK(file);
  o << "FILE=" << (file_ok ? "OK " : "FAIL ") << file << "\n";
  check(file_ok, "file");

  const std::string share_text =
      "我用夸克网盘给你分享了「示例文件合集」，链接：https://pan.quark.cn/s/0a1b2c3d4e5f 提取码：7abc\n"
      "通过网盘分享的文件：示例图片.jpg\n链接: https://pan.baidu.com/s/1xYzAbCdEf12-ghIjKlMnOp?pwd=a1b2 提取码: a1b2\n"
      "magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=demo";
  std::string detected = take(g_api.detect(share_text.c_str()));
  const bool share_ok = HasOK(detected) || detected.find("\"shares\":[{") != std::string::npos;
  const bool share_fields = detected.find("\"provider\":\"quark\"") != std::string::npos &&
                            detected.find("\"provider\":\"baidu\"") != std::string::npos &&
                            detected.find("\"provider\":\"torrent\"") != std::string::npos;
  o << "SHARE=" << (share_ok && share_fields ? "OK " : "FAIL ") << detected << "\n";
  check(share_ok && share_fields, "share");

  all_ok = failed.empty();
  o << "PROBE_RESULT=" << (all_ok ? "PASS" : "FAIL");
  if (!all_ok) {
    o << " failed_checks=";
    for (size_t i = 0; i < failed.size(); ++i) {
      if (i) o << ",";
      o << failed[i];
    }
  }
  o << "\n";
  return o.str();
}

napi_value RunProbeNapi(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 1) {
    napi_value out = nullptr;
    napi_create_string_utf8(env, "PROBE_RESULT=FAIL failed_checks=missing_io_path\n", NAPI_AUTO_LENGTH, &out);
    return out;
  }
  const std::string io_path = GetArg(env, argv[0]);
  std::lock_guard<std::mutex> lock(g_mu);
  bool all_ok = false;
  std::string result;
  try {
    result = RunProbe(io_path, all_ok);
  } catch (const std::exception& e) {
    result = std::string("PROBE_RESULT=FAIL exception=") + e.what() + "\n";
  } catch (...) {
    result = "PROBE_RESULT=FAIL exception=unknown\n";
  }
  napi_value out = nullptr;
  napi_create_string_utf8(env, result.c_str(), result.size(), &out);
  return out;
}

napi_value Init(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"runProbe", nullptr, RunProbeNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

}  // namespace

static napi_module g_probe_module = {
    1,
    0,
    nullptr,
    Init,
    "probenapi",
    nullptr,
};

extern "C" __attribute__((constructor)) void RegisterProbeModule(void) {
  napi_module_register(&g_probe_module);
}
