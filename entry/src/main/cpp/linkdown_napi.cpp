#include <napi/native_api.h>
#include <Python.h>
#include <dlfcn.h>
#include <mutex>
#include <string>
#include <vector>
#include <cstdlib>

static std::mutex g_mu;
static bool g_inited = false;
static PyObject* g_bridge = nullptr;

napi_value Remux(napi_env env, napi_callback_info info);

static napi_value MakeStr(napi_env env, const std::string& s) {
  napi_value out = nullptr;
  napi_create_string_utf8(env, s.c_str(), s.size(), &out);
  return out;
}

static std::string GetStr(napi_env env, napi_value v) {
  size_t n = 0;
  napi_get_value_string_utf8(env, v, nullptr, 0, &n);
  std::string buf(n + 1, '\0');
  napi_get_value_string_utf8(env, v, buf.data(), n + 1, &n);
  buf.resize(n);
  return buf;
}

static void Preload(const std::string& dir, const char* name) {
  std::string path = dir + "/" + name;
  dlopen(path.c_str(), RTLD_NOW | RTLD_GLOBAL);
}

// init(pythonHome): initialise embedded CPython once; returns "OK" or an error string.
static napi_value InitPython(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 1) return MakeStr(env, "ERR: missing home");
  std::string home = GetStr(env, argv[0]);
  std::lock_guard<std::mutex> lock(g_mu);
  if (g_inited) return MakeStr(env, "OK");

  Dl_info dli{};
  std::string dir;
  if (dladdr(reinterpret_cast<void*>(&InitPython), &dli) && dli.dli_fname) {
    std::string self = dli.dli_fname;
    size_t pos = self.rfind('/');
    if (pos != std::string::npos) dir = self.substr(0, pos);
  }
  if (!dir.empty()) Preload(dir, "libpython3.12.so.1.0");
  for (const char* lib : {"libssl.so.3", "libcrypto.so.3", "libffi.so.8", "libz.so.1",
                          "libmpdec.so.4", "libsqlite3.so", "liblzma.so.5", "libbz2.so.1.0",
                          "libintl.so.8", "libuuid.so.1"}) {
    if (!dir.empty()) Preload(dir, lib);
  }

  setenv("PYTHONHOME", home.c_str(), 1);
  std::string site = home + "/lib/python3.12/site-packages";
  std::string pypath = dir.empty() ? site : (site + ":" + dir);
  setenv("PYTHONPATH", pypath.c_str(), 1);
  setenv("PYTHONDONTWRITEBYTECODE", "1", 1);
  setenv("PYTHONUNBUFFERED", "1", 1);
  setenv("PYTHONNOUSERSITE", "1", 1);
  std::string cert = home + "/certs/cacert.pem";
  setenv("SSL_CERT_FILE", cert.c_str(), 1);

  Py_InitializeEx(0);
  if (!Py_IsInitialized()) return MakeStr(env, "ERR: Py_InitializeEx failed");
  g_bridge = PyImport_ImportModule("bridge");
  if (!g_bridge) {
    PyErr_Print();
    Py_FinalizeEx();
    return MakeStr(env, "ERR: import bridge failed");
  }
  PyEval_SaveThread();
  g_inited = true;
  return MakeStr(env, "OK");
}

// invoke(method, argsJson) -> JSON string. Python bridge keeps long work on its own thread.
static napi_value Invoke(napi_env env, napi_callback_info info) {
  size_t argc = 2;
  napi_value argv[2] = {nullptr, nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc < 2) return MakeStr(env, "{\"ok\":false,\"error\":\"missing args\"}");
  std::string method = GetStr(env, argv[0]);
  std::string args = GetStr(env, argv[1]);
  if (!g_inited) return MakeStr(env, "{\"ok\":false,\"error\":\"not initialized\"}");

  PyGILState_STATE gil = PyGILState_Ensure();
  napi_value out;
  PyObject* fn = PyObject_GetAttrString(g_bridge, "invoke");
  PyObject* result = fn ? PyObject_CallFunction(fn, "ss", method.c_str(), args.c_str()) : nullptr;
  if (result && PyUnicode_Check(result)) {
    const char* text = PyUnicode_AsUTF8(result);
    out = MakeStr(env, text ? text : "{\"ok\":false,\"error\":\"empty result\"}");
  } else {
    PyErr_Print();
    out = MakeStr(env, "{\"ok\":false,\"error\":\"python invoke failed\"}");
  }
  Py_XDECREF(result);
  Py_XDECREF(fn);
  PyGILState_Release(gil);
  return out;
}

static napi_value InitModule(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"init", nullptr, InitPython, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"invoke", nullptr, Invoke, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"remux", nullptr, Remux, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

static napi_module g_module = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = InitModule,
    .nm_modname = "linkdown",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterLinkdownModule(void) {
  napi_module_register(&g_module);
}
