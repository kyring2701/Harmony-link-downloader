package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"runtime"
	"sync"
	"sync/atomic"
	"time"
	"unsafe"

	"goohosprobe/share"
)

const probeBuild = "openharmony/arm64"

var foreignCalls atomic.Int64

func jsonString(v any) *C.char {
	b, err := json.Marshal(v)
	if err != nil {
		return C.CString(`{"ok":false,"error":"json marshal failed"}`)
	}
	return C.CString(string(b))
}

//export GoProbeVersion
func GoProbeVersion() *C.char {
	return C.CString(fmt.Sprintf("go=%s runtime=%s/%s compiler=%s probeBuild=%s",
		runtime.Version(), runtime.GOOS, runtime.GOARCH, runtime.Compiler, probeBuild))
}

//export GoProbeAdd
func GoProbeAdd(a, b C.int) C.int {
	return a + b
}

//export GoProbeEcho
func GoProbeEcho(in *C.char) *C.char {
	return C.CString(C.GoString(in))
}

//export GoProbeFree
func GoProbeFree(p *C.char) {
	C.free(unsafe.Pointer(p))
}

//export GoProbeCounter
func GoProbeCounter(delta C.longlong) C.longlong {
	return C.longlong(foreignCalls.Add(int64(delta)))
}

//export GoProbeCounterReset
func GoProbeCounterReset() {
	foreignCalls.Store(0)
}

//export GoProbeGoroutines
func GoProbeGoroutines(workers, iterations C.int) *C.char {
	w, n := int(workers), int(iterations)
	if w < 1 {
		w = 1
	}
	if w > 64 {
		w = 64
	}
	if n < 1 {
		n = 1
	}
	if n > 100000 {
		n = 100000
	}
	var wg sync.WaitGroup
	var total atomic.Int64
	for i := 0; i < w; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < n; j++ {
				total.Add(1)
			}
		}()
	}
	wg.Wait()
	return jsonString(map[string]any{
		"ok":         total.Load() == int64(w)*int64(n),
		"workers":    w,
		"iterations": n,
		"total":      total.Load(),
	})
}

//export GoProbeHTTP
func GoProbeHTTP(rawURL *C.char) *C.char {
	url := C.GoString(rawURL)
	client := &http.Client{Timeout: 15 * time.Second}
	req, err := http.NewRequest(http.MethodGet, url, nil)
	if err != nil {
		return jsonString(map[string]any{"ok": false, "url": url, "error": err.Error()})
	}
	req.Header.Set("User-Agent", "go-ohos-probe/1.0")
	resp, err := client.Do(req)
	if err != nil {
		return jsonString(map[string]any{"ok": false, "url": url, "error": err.Error()})
	}
	defer resp.Body.Close()
	body, readErr := io.ReadAll(io.LimitReader(resp.Body, 8192))
	if readErr != nil {
		return jsonString(map[string]any{"ok": false, "url": url, "status": resp.StatusCode, "error": readErr.Error()})
	}
	return jsonString(map[string]any{
		"ok":         resp.StatusCode >= 200 && resp.StatusCode < 400,
		"url":        url,
		"status":     resp.StatusCode,
		"bytesRead":  len(body),
		"tls":        resp.TLS != nil,
		"contentType": resp.Header.Get("Content-Type"),
	})
}

//export GoProbeFile
func GoProbeFile(path, content *C.char) *C.char {
	p := C.GoString(path)
	want := C.GoString(content)
	if p == "" {
		return jsonString(map[string]any{"ok": false, "error": "empty path"})
	}
	_ = os.Remove(p)
	if err := os.WriteFile(p, []byte(want), 0600); err != nil {
		return jsonString(map[string]any{"ok": false, "error": "write: " + err.Error()})
	}
	got, err := os.ReadFile(p)
	if err != nil {
		return jsonString(map[string]any{"ok": false, "error": "read: " + err.Error()})
	}
	st, statErr := os.Stat(p)
	if statErr != nil {
		return jsonString(map[string]any{"ok": false, "error": "stat: " + statErr.Error()})
	}
	removeErr := os.Remove(p)
	_, afterErr := os.Stat(p)
	return jsonString(map[string]any{
		"ok":      string(got) == want && removeErr == nil && os.IsNotExist(afterErr),
		"bytes":   len(got),
		"match":   string(got) == want,
		"mode":    fmt.Sprintf("%o", st.Mode().Perm()),
		"removed": removeErr == nil && os.IsNotExist(afterErr),
	})
}

//export GoProbeDetect
func GoProbeDetect(text *C.char) *C.char {
	result := share.Detect(C.GoString(text))
	return jsonString(result)
}

func main() {}
