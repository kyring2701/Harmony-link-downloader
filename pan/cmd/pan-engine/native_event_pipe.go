package main

import (
	"bytes"
	"encoding/json"
	"log"
	"strings"
	"sync"
)

// nativeEventPipe collects the original pan-engine stdout protocol lines
// (replies and events) so NAPI can drain them with pollEvents().
type nativeEventPipe struct {
	mu              sync.Mutex
	lines           []string
	progressLines   int
	expendableLines int
	criticalWarned  bool
	compactCount    int // exposed to package tests for backlog CPU regression coverage
}

const (
	nativeMaxPendingLines = 512
	nativeMaxDrainLines   = 256
	// nativeHardPendingLines is a soft backlog threshold, NOT a strict hard cap.
	// Replies, terminal task snapshots, errors and captcha events are never dropped,
	// so an all-critical backlog can exceed this value instead of deadlocking the
	// producer or corrupting the protocol. Below/at the threshold we shed only
	// expendable progress/process notifications. Progress JSON is compacted
	// incrementally once enough progress lines accumulate instead of on every push.
	nativeHardPendingLines     = 16384
	nativeProgressCompactCount = 64
)

func isExpendableEvent(name string) bool {
	switch name {
	case "progress", "addProgress", "listProgress", "cleanupWarning":
		return true
	}
	return false
}

func (q *nativeEventPipe) push(line string) {
	name := nativeEventName(line)
	q.mu.Lock()
	q.lines = append(q.lines, line)
	if name == "progress" {
		q.progressLines++
	} else if isExpendableEvent(name) {
		q.expendableLines++
	}
	// Only merge progress when backlog is large AND a meaningful batch of new
	// progress lines accumulated. This avoids repeatedly unmarshalling all 512+
	// backlog lines on every single production event.
	if len(q.lines) >= nativeMaxPendingLines && q.progressLines >= nativeProgressCompactCount {
		q.compactProgressLocked()
	}
	if len(q.lines) >= nativeHardPendingLines {
		if q.expendableLines > 0 {
			q.dropLowPriorityLocked()
		} else if !q.criticalWarned {
			log.Printf("native event backlog has %d critical events (soft threshold %d); keeping all replies/terminal/error/captcha events to avoid deadlock", len(q.lines), nativeHardPendingLines)
			q.criticalWarned = true
		}
	} else {
		q.criticalWarned = false
	}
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
// soft backlog threshold is reached. Replies and terminal task events (tasks,
// error, fatal, captcha, xunleiWeb) are never dropped here.
func (q *nativeEventPipe) dropLowPriorityLocked() {
	// 第一轮：合并后的 progress（后续进度/ tasks 快照会补齐最新值）。
	for i, line := range q.lines {
		if nativeEventName(line) == "progress" {
			q.lines = append(q.lines[:i], q.lines[i+1:]...)
			q.progressLines--
			return
		}
	}
	// 第二轮：可丢弃的过程提示。
	for i, line := range q.lines {
		if isExpendableEvent(nativeEventName(line)) {
			q.lines = append(q.lines[:i], q.lines[i+1:]...)
			q.expendableLines--
			return
		}
	}
}

// compactProgressLocked merges queued progress events to the newest item per
// task while preserving every non-progress line (replies, task state changes,
// completion/failure/cancel notifications) and their relative order. It only
// runs when the native consumer is far behind and a batch of progress lines has
// accumulated, so normal event ordering is unchanged.
func (q *nativeEventPipe) compactProgressLocked() {
	q.compactCount++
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
	q.progressLines = 0
	q.expendableLines = 0
	for _, line := range q.lines {
		name := nativeEventName(line)
		if name == "progress" {
			q.progressLines++
		} else if isExpendableEvent(name) {
			q.expendableLines++
		}
	}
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
	for _, line := range q.lines[:n] {
		name := nativeEventName(line)
		if name == "progress" {
			q.progressLines--
		} else if isExpendableEvent(name) {
			q.expendableLines--
		}
	}
	// Copy the remainder into a fresh slice so consumed strings can be
	// garbage-collected and the retained backing array stays small.
	rest := make([]string, len(q.lines)-n)
	copy(rest, q.lines[n:])
	q.lines = rest
	return out
}
