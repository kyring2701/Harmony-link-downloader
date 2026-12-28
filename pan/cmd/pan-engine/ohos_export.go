//go:build ohosnapi

package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"bufio"
	"bytes"
	"context"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"unsafe"

	"pandl/internal/account"
	"pandl/internal/config"
	"pandl/internal/core"
)

// nativeEventPipe collects the original pan-engine stdout protocol lines
// (replies and events) so NAPI can drain them with pollEvents().
type nativeEventPipe struct {
	mu    sync.Mutex
	lines []string
}

const (
	nativeMaxPendingLines = 512
	nativeMaxDrainLines   = 256
	// 非进度事件（回复、终态、验证码等）不能丢弃，但也不能无限增长。
	// 达到硬上限时只淘汰最早的低优先级进度/提示类事件。
	nativeHardPendingLines = 16384
)

func (q *nativeEventPipe) push(line string) {
	q.mu.Lock()
	if len(q.lines) >= nativeMaxPendingLines {
		q.compactProgressLocked()
	}
	if len(q.lines) >= nativeHardPendingLines {
		q.dropLowPriorityLocked()
	}
	q.lines = append(q.lines, line)
	q.mu.Unlock()
}

func nativeEventName(line string) string {
	const marker = `"event":"`
	i := strings.Index(line, marker)
	if i < 0 {
		return ""
	}
	rest := line[i+len(marker):]
	j := strings.IndexByte(rest, '"')
	if j < 0 {
		return ""
	}
	return rest[:j]
}

// dropLowPriorityLocked removes at most one oldest expendable line when the
// backlog reaches the hard limit. Replies and terminal task events (tasks,
// error, fatal, captcha, xunleiWeb) are never dropped here.
func (q *nativeEventPipe) dropLowPriorityLocked() {
	// 第一轮：合并后的 progress（后续进度/ tasks 快照会补齐最新值）。
	for i, line := range q.lines {
		if nativeEventName(line) == "progress" {
			q.lines = append(q.lines[:i], q.lines[i+1:]...)
			return
		}
	}
	// 第二轮：可丢弃的过程提示。
	for i, line := range q.lines {
		switch nativeEventName(line) {
		case "addProgress", "listProgress", "cleanupWarning":
			q.lines = append(q.lines[:i], q.lines[i+1:]...)
			return
		}
	}
	// 极端情况下全是不可丢失的事件：保留全部，不能为了有界而破坏协议。
	log.Printf("native event backlog exceeds %d non-progress lines; keeping all critical events", nativeHardPendingLines)
}

// compactProgressLocked merges queued progress events to the newest item per
// task while preserving every non-progress line (replies, task state changes,
// completion/failure/cancel notifications) and their relative order. It only
// runs when the native consumer is far behind, so normal event ordering is
// unchanged.
func (q *nativeEventPipe) compactProgressLocked() {
	type envelope struct {
		Event string `json:"event"`
		Data  struct {
			Items []json.RawMessage `json:"items"`
		} `json:"data"`
	}
	type progressID struct {
		ID string `json:"id"`
	}
	merged := make(map[string]json.RawMessage)
	order := make([]string, 0, len(q.lines))
	kept := make([]string, 0, len(q.lines))
	progressAt := -1
	for _, line := range q.lines {
		var msg envelope
		if json.Unmarshal([]byte(line), &msg) == nil && msg.Event == "progress" && len(msg.Data.Items) > 0 {
			if progressAt < 0 {
				progressAt = len(kept)
			}
			for _, raw := range msg.Data.Items {
				var item progressID
				if json.Unmarshal(raw, &item) == nil && item.ID != "" {
					if _, ok := merged[item.ID]; !ok {
						order = append(order, item.ID)
					}
					merged[item.ID] = raw
				}
			}
			continue
		}
		kept = append(kept, line)
	}
	if len(merged) > 0 {
		var b bytes.Buffer
		b.WriteString(`{"event":"progress","data":{"items":[`)
		for i, id := range order {
			if i > 0 {
				b.WriteByte(',')
			}
			b.Write(merged[id])
		}
		b.WriteString(`]}}`)
		if progressAt < 0 || progressAt > len(kept) {
			progressAt = len(kept)
		}
		// 放回第一条进度事件的位置，保证不越过其后产生的 tasks 终态快照。
		kept = append(kept, "")
		copy(kept[progressAt+1:], kept[progressAt:])
		kept[progressAt] = b.String()
	}
	q.lines = kept
}

func (q *nativeEventPipe) drain() string {
	q.mu.Lock()
	defer q.mu.Unlock()
	if len(q.lines) == 0 {
		return ""
	}
	n := len(q.lines)
	if n > nativeMaxDrainLines {
		n = nativeMaxDrainLines
	}
	out := strings.Join(q.lines[:n], "\n")
	// Copy the remainder into a fresh slice so consumed strings can be
	// garbage-collected and the retained backing array stays small.
	rest := make([]string, len(q.lines)-n)
	copy(rest, q.lines[n:])
	q.lines = rest
	return out
}

var nativeEvents nativeEventPipe

var nativeState struct {
	mu          sync.Mutex // serializes lifecycle and invoke calls (the original stdin loop is sequential)
	initialized bool
	closed      bool
	core        *core.Core
	server      *server
	bridge      *bridge
	out         *writer
	pipeW       *io.PipeWriter
	unlock      func()
	logFile     *os.File
}

func cString(s string) *C.char {
	return C.CString(s)
}

func closeNativeOutputLocked() {
	if nativeState.pipeW != nil {
		_ = nativeState.pipeW.Close()
		nativeState.pipeW = nil
	}
	if nativeState.unlock != nil {
		nativeState.unlock()
		nativeState.unlock = nil
	}
	log.SetOutput(io.Discard)
	if nativeState.logFile != nil {
		_ = nativeState.logFile.Close()
		nativeState.logFile = nil
	}
}

// sandboxProtector creates a per-installation AES-256-GCM account key inside
// the app's private data directory. HarmonyOS has no DPAPI; the original
// desktop shell normally supplies PAN_ENGINE_KEY from the OS keystore.
func sandboxProtector(dataDir string) (account.Protector, error) {
	keyPath := filepath.Join(dataDir, "account.key")
	key, err := os.ReadFile(keyPath)
	if err != nil {
		if !os.IsNotExist(err) {
			return nil, err
		}
		key = make([]byte, 32)
		if _, err := rand.Read(key); err != nil {
			return nil, err
		}
		f, err := os.OpenFile(keyPath, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
		if err != nil {
			return nil, err
		}
		_, werr := f.Write(key)
		cerr := f.Close()
		if werr != nil {
			return nil, werr
		}
		if cerr != nil {
			return nil, cerr
		}
	}
	if len(key) != 32 {
		return nil, fmt.Errorf("本地账号密钥长度应为 32 字节，实际 %d", len(key))
	}
	return account.NewKeyProtector(key)
}

// PanInit starts the unmodified original core and command server. The data
// directory and download directory must be writable app-sandbox paths.
//
// It returns an empty string on success, otherwise a diagnostic message.
// The returned C string must be released with PanFree.
//
//export PanInit
func PanInit(dataDir, downloadDir, appVersion *C.char) *C.char {
	data := C.GoString(dataDir)
	download := C.GoString(downloadDir)
	appVer := C.GoString(appVersion)
	if strings.TrimSpace(data) == "" || strings.TrimSpace(download) == "" {
		return cString("dataDir 和 downloadDir 不能为空")
	}

	nativeState.mu.Lock()
	defer nativeState.mu.Unlock()
	if nativeState.initialized {
		if nativeState.closed {
			return cString("引擎已关闭，不能在同一进程内重复初始化")
		}
		return cString("引擎已经初始化")
	}
	if err := os.MkdirAll(data, 0o755); err != nil {
		return cString("无法创建数据目录：" + err.Error())
	}
	if err := os.MkdirAll(download, 0o755); err != nil {
		return cString("无法创建下载目录：" + err.Error())
	}

	if f, err := os.OpenFile(filepath.Join(data, "pan-native.log"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600); err == nil {
		nativeState.logFile = f
		log.SetOutput(f)
	} else {
		log.SetOutput(os.Stderr)
	}
	log.SetFlags(log.LstdFlags | log.Lmicroseconds)
	log.Printf("pan native init: version=%s data=%s download=%s", version, data, download)

	unlock, err := lockDir(data)
	if err != nil {
		closeNativeOutputLocked()
		return cString("网盘下载数据正被另一个进程使用")
	}
	nativeState.unlock = unlock

	prot, err := keyProtectorFromEnv()
	if err != nil {
		if os.Getenv("PAN_ENGINE_KEY") != "" || account.DefaultProtector() != nil {
			closeNativeOutputLocked()
			return cString("账号加密密钥不对：" + err.Error())
		}
		prot, err = sandboxProtector(data)
		if err != nil {
			closeNativeOutputLocked()
			return cString("无法准备账号加密密钥：" + err.Error())
		}
	}

	pr, pw := io.Pipe()
	out := &writer{w: bufio.NewWriterSize(pw, 64<<10)}
	ev := &nativeEvents
	ev.mu.Lock()
	ev.lines = ev.lines[:0]
	ev.mu.Unlock()
	nativeState.pipeW = pw
	nativeState.out = out
	go func() {
		r := bufio.NewReaderSize(pr, 1<<20)
		for {
			line, rerr := r.ReadBytes('\n')
			if len(line) > 0 {
				line = bytes.TrimRight(line, "\r\n")
				if len(line) > 0 {
					ev.push(string(line))
				}
			}
			if rerr != nil {
				_ = pr.Close()
				return
			}
		}
	}()

	br := newBridge(out)
	c, err := core.New(core.Options{
		Interactive: true,
		DataDir:     data,
		Defaults:    config.Defaults(download),
		Events:      br,
		Protector:   prot,
		AppVersion:  appVer,
	})
	if err != nil {
		br.close()
		closeNativeOutputLocked()
		return cString("网盘下载核心启动失败：" + err.Error())
	}
	c.Telegram.SetEvents(br)
	c.Start()
	s := &server{core: c, out: out, inflight: map[int64]context.CancelFunc{}}
	s.base, s.stop = context.WithCancel(context.Background())
	nativeState.core = c
	nativeState.server = s
	nativeState.bridge = br
	nativeState.initialized = true
	out.send(event{Event: "ready", Data: map[string]any{"version": version, "settings": c.Queue.Settings(), "loginWarning": c.LoginWarning}})
	return cString("")
}

// PanInvoke accepts one original pan-engine request line:
//
//	{"id":1,"method":"openShare","params":{...}}
//
// It returns immediately after handing the request to the original server,
// except for "shutdown". The original reply and all events are returned later
// by PanPollEvents, with the original command names, JSON shapes and ids.
//
// It returns an empty string when accepted, otherwise a diagnostic message.
// The returned C string must be released with PanFree.
//
//export PanInvoke
func PanInvoke(reqJSON *C.char) *C.char {
	raw := C.GoString(reqJSON)
	var req request
	if err := json.Unmarshal([]byte(raw), &req); err != nil {
		return cString("无效的请求 JSON：" + err.Error())
	}

	nativeState.mu.Lock()
	defer nativeState.mu.Unlock()
	if !nativeState.initialized {
		return cString("引擎尚未初始化")
	}
	if nativeState.closed {
		return cString("引擎已关闭")
	}
	s := nativeState.server
	if req.Method == "shutdown" {
		// Same ordering as the original stdin loop in main.go.
		s.shutdown(nativeState.bridge)
		s.out.send(reply{ID: req.ID, Result: true})
		nativeState.closed = true
		closeNativeOutputLocked()
		return cString("")
	}
	s.handle(req)
	return cString("")
}

// PanPollEvents returns all queued original protocol lines since the previous
// call, separated by '\n' (no trailing newline). The returned C string must be
// released with PanFree. An empty string means no pending output.
//
//export PanPollEvents
func PanPollEvents() *C.char {
	return cString(nativeEvents.drain())
}

// PanShutdown stops the original core and releases the data-directory lock.
// Calling it after the "shutdown" command is harmless.
//
// It returns an empty string (or a diagnostic message).
// The returned C string must be released with PanFree.
//
//export PanShutdown
func PanShutdown() *C.char {
	nativeState.mu.Lock()
	defer nativeState.mu.Unlock()
	if !nativeState.initialized || nativeState.closed {
		return cString("")
	}
	nativeState.server.shutdown(nativeState.bridge)
	nativeState.closed = true
	closeNativeOutputLocked()
	return cString("")
}

// PanFree releases any C string returned by the exported functions.
//
//export PanFree
func PanFree(p *C.char) {
	C.free(unsafe.Pointer(p))
}
