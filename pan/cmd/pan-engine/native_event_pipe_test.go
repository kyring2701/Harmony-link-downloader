package main

import (
	"encoding/json"
	"fmt"
	"strings"
	"testing"
)

func progressEvent(id string, value int) string {
	return fmt.Sprintf(`{"event":"progress","data":{"items":[{"id":%q,"downloaded":%d,"size":100}]}}`, id, value)
}

func criticalEvent(name string, seq int) string {
	return fmt.Sprintf(`{"event":%q,"data":{"seq":%d}}`, name, seq)
}

func drainAll(q *nativeEventPipe) []string {
	var out []string
	for {
		chunk := q.drain()
		if chunk == "" {
			break
		}
		lines := strings.Split(chunk, "\n")
		if len(lines) > nativeMaxDrainLines {
			panic("drain exceeded nativeMaxDrainLines")
		}
		out = append(out, lines...)
	}
	return out
}

func isCritical(name string) bool {
	return name != "" && !isExpendableEvent(name)
}

type progressItem struct {
	ID         string `json:"id"`
	Downloaded int    `json:"downloaded"`
	Size       int    `json:"size"`
}

func parseProgress(t *testing.T, line string) []progressItem {
	t.Helper()
	var env struct {
		Event string `json:"event"`
		Data  struct {
			Items []progressItem `json:"items"`
		} `json:"data"`
	}
	if err := json.Unmarshal([]byte(line), &env); err != nil {
		t.Fatalf("bad progress json: %v line=%s", err, line)
	}
	if env.Event != "progress" {
		t.Fatalf("expected progress event, got %q", env.Event)
	}
	return env.Data.Items
}

func TestNativeEventPipeManyProgress(t *testing.T) {
	q := &nativeEventPipe{}
	const total = 5000
	for i := 0; i < total; i++ {
		q.push(progressEvent("task-A", i))
	}
	if q.compactCount == 0 {
		t.Fatal("expected progress compaction under backlog")
	}
	if q.compactCount > 100 {
		t.Fatalf("progress compaction ran too often: %d", q.compactCount)
	}
	lines := drainAll(q)
	last := -1
	for _, line := range lines {
		if nativeEventName(line) == "progress" {
			for _, item := range parseProgress(t, line) {
				if item.ID == "task-A" {
					last = item.Downloaded
				}
			}
		}
	}
	if last != total-1 {
		t.Fatalf("expected latest progress %d, got %d", total-1, last)
	}
	if len(q.lines) != 0 || q.progressLines != 0 || q.expendableLines != 0 {
		t.Fatalf("queue not empty/counts stale: len=%d p=%d e=%d", len(q.lines), q.progressLines, q.expendableLines)
	}
}

func TestNativeEventPipeManyProgressUniqueTasks(t *testing.T) {
	q := &nativeEventPipe{}
	const total = 2000
	for i := 0; i < total; i++ {
		q.push(progressEvent(fmt.Sprintf("task-%d", i), i))
	}
	seen := make(map[string]int)
	for _, line := range drainAll(q) {
		if nativeEventName(line) == "progress" {
			for _, item := range parseProgress(t, line) {
				seen[item.ID] = item.Downloaded
			}
		}
	}
	if len(seen) != total {
		t.Fatalf("expected %d task progress entries, got %d", total, len(seen))
	}
	for i := 0; i < total; i++ {
		id := fmt.Sprintf("task-%d", i)
		if seen[id] != i {
			t.Fatalf("task %s latest progress mismatch: got %d want %d", id, seen[id], i)
		}
	}
}

func TestNativeEventPipeManyNonProgressSoftCap(t *testing.T) {
	q := &nativeEventPipe{}
	const total = 20000
	for i := 0; i < total; i++ {
		q.push(criticalEvent("tasks", i))
	}
	if len(q.lines) != total {
		t.Fatalf("critical events must not be dropped: len=%d want=%d", len(q.lines), total)
	}
	if !q.criticalWarned {
		t.Fatal("expected single critical-backlog warning state")
	}
	lines := drainAll(q)
	if len(lines) != total {
		t.Fatalf("drained %d lines want %d", len(lines), total)
	}
	for i, line := range lines {
		var env struct {
			Event string `json:"event"`
			Data  struct {
				Seq int `json:"seq"`
			} `json:"data"`
		}
		if err := json.Unmarshal([]byte(line), &env); err != nil {
			t.Fatal(err)
		}
		if env.Event != "tasks" || env.Data.Seq != i {
			t.Fatalf("order/event corrupted at %d: %s", i, line)
		}
	}
}

func TestNativeEventPipeMixedCriticalOrderAndFinalEvents(t *testing.T) {
	q := &nativeEventPipe{}
	type expect struct {
		name string
		seq  int
	}
	var want []expect
	seq := 0
	addCritical := func(name string) {
		seq++
		want = append(want, expect{name: name, seq: seq})
		q.push(criticalEvent(name, seq))
	}
	q.push(progressEvent("A", 1))
	addCritical("reply")
	q.push(progressEvent("B", 2))
	addCritical("tasks")
	q.push(progressEvent("A", 3))
	addCritical("error")
	addCritical("captcha")
	addCritical("tasks")
	q.push(progressEvent("B", 4))
	addCritical("fatal")
	q.push(progressEvent("A", 5))
	// Build enough backlog to exercise progress compaction while the consumer
	// is stalled; the critical sequence above must remain intact.
	for i := 0; i < 600; i++ {
		q.push(progressEvent("filler", i))
	}

	lines := drainAll(q)
	var got []expect
	merged := map[string]int{}
	for _, line := range lines {
		name := nativeEventName(line)
		if name == "progress" {
			for _, item := range parseProgress(t, line) {
				merged[item.ID] = item.Downloaded
			}
			continue
		}
		if !isCritical(name) {
			continue
		}
		var env struct {
			Event string `json:"event"`
			Data  struct {
				Seq int `json:"seq"`
			} `json:"data"`
		}
		if err := json.Unmarshal([]byte(line), &env); err != nil {
			t.Fatal(err)
		}
		got = append(got, expect{name: env.Event, seq: env.Data.Seq})
	}
	if len(got) != len(want) {
		t.Fatalf("critical events lost: got %d want %d", len(got), len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("critical order mismatch at %d: got %+v want %+v", i, got[i], want[i])
		}
	}
	if merged["A"] != 5 || merged["B"] != 4 {
		t.Fatalf("latest progress not preserved: %+v", merged)
	}
	if merged["filler"] != 599 {
		t.Fatalf("latest filler progress not preserved: %+v", merged)
	}
}

func TestNativeEventPipePauseResumeRetryOrdering(t *testing.T) {
	q := &nativeEventPipe{}
	events := []string{
		`{"event":"reply","data":{"id":1}}`,
		progressEvent("A", 10),
		`{"event":"tasks","data":{"status":"paused"}}`,
		progressEvent("A", 20),
		`{"event":"tasks","data":{"status":"running"}}`,
		`{"event":"tasks","data":{"status":"failed"}}`,
		progressEvent("A", 30),
		`{"event":"tasks","data":{"status":"queued"}}`,
		progressEvent("A", 40),
		`{"event":"tasks","data":{"status":"completed"}}`,
		progressEvent("B", 50),
	}
	for _, line := range events {
		q.push(line)
	}
	lines := drainAll(q)
	var statuses []string
	progress := map[string]int{}
	for _, line := range lines {
		name := nativeEventName(line)
		if name == "progress" {
			for _, item := range parseProgress(t, line) {
				progress[item.ID] = item.Downloaded
			}
			continue
		}
		if name == "tasks" && strings.Contains(line, `"status"`) {
			var env struct {
				Data struct {
					Status string `json:"status"`
				} `json:"data"`
			}
			if err := json.Unmarshal([]byte(line), &env); err != nil {
				t.Fatal(err)
			}
			statuses = append(statuses, env.Data.Status)
		}
	}
	want := []string{"paused", "running", "failed", "queued", "completed"}
	if strings.Join(statuses, ",") != strings.Join(want, ",") {
		t.Fatalf("pause/resume/retry order mismatch: got %v want %v", statuses, want)
	}
	final := statuses[len(statuses)-1]
	if final != "completed" || progress["A"] != 40 || progress["B"] != 50 {
		t.Fatalf("final state inconsistent: status=%s progress=%+v", final, progress)
	}
}

func TestNativeEventPipeConsumerStoppedLongThenRecovery(t *testing.T) {
	q := &nativeEventPipe{}
	const criticalTotal = 1000
	seq := 0
	// Producer runs for a long time while the consumer never calls drain.
	for i := 0; i < 15000; i++ {
		q.push(progressEvent(fmt.Sprintf("task-%d", i%17), i))
		if i%15 == 0 && seq < criticalTotal {
			seq++
			q.push(criticalEvent("reply", seq))
		}
	}
	if seq != criticalTotal {
		t.Fatalf("test setup produced %d critical events, want %d", seq, criticalTotal)
	}
	lines := drainAll(q)
	gotSeq := 0
	for _, line := range lines {
		name := nativeEventName(line)
		if isCritical(name) {
			var env struct {
				Data struct {
					Seq int `json:"seq"`
				} `json:"data"`
			}
			if err := json.Unmarshal([]byte(line), &env); err != nil {
				t.Fatal(err)
			}
			if env.Data.Seq != gotSeq+1 {
				t.Fatalf("critical sequence mismatch: got %d want %d", env.Data.Seq, gotSeq+1)
			}
			gotSeq++
		}
	}
	if gotSeq != criticalTotal {
		t.Fatalf("critical events lost after long stall: got %d want %d", gotSeq, criticalTotal)
	}
	if len(q.lines) != 0 || q.progressLines != 0 || q.expendableLines != 0 {
		t.Fatalf("queue not clean after recovery drain: len=%d p=%d e=%d", len(q.lines), q.progressLines, q.expendableLines)
	}
	// Producer must remain usable and consumer gets subsequent events.
	q.push(criticalEvent("reply", 99999))
	after := drainAll(q)
	if len(after) != 1 || !strings.Contains(after[0], "99999") {
		t.Fatalf("post-recovery event missing: %v", after)
	}
}

func TestNativeEventPipeSoftThresholdDropsExpendableNotCritical(t *testing.T) {
	q := &nativeEventPipe{}
	for i := 0; i < 17000; i++ {
		q.push(fmt.Sprintf(`{"event":"addProgress","data":{"seq":%d}}`, i))
	}
	for i := 0; i < 200; i++ {
		q.push(criticalEvent("reply", 100000+i))
	}
	if len(q.lines) > nativeHardPendingLines {
		t.Fatalf("soft threshold should shed expendable lines: len=%d threshold=%d", len(q.lines), nativeHardPendingLines)
	}
	lines := drainAll(q)
	gotReplies := 0
	nextExpected := 100000
	for _, line := range lines {
		if nativeEventName(line) == "reply" {
			var env struct {
				Data struct {
					Seq int `json:"seq"`
				} `json:"data"`
			}
			if err := json.Unmarshal([]byte(line), &env); err != nil {
				t.Fatal(err)
			}
			if env.Data.Seq != nextExpected {
				t.Fatalf("reply order mismatch: got %d want %d", env.Data.Seq, nextExpected)
			}
			nextExpected++
			gotReplies++
		}
	}
	if gotReplies != 200 {
		t.Fatalf("critical replies dropped under backlog: got %d want 200", gotReplies)
	}
}

func TestNativeEventPipeProgressCompactionCPUPath(t *testing.T) {
	q := &nativeEventPipe{}
	for i := 0; i < 600; i++ {
		q.push(criticalEvent("reply", i))
	}
	for i := 0; i < 5000; i++ {
		q.push(progressEvent(fmt.Sprintf("task-%d", i%20), i))
	}
	if q.compactCount > 200 {
		t.Fatalf("backlog repeatedly recompacted JSON on every push: compactCount=%d", q.compactCount)
	}
	lines := drainAll(q)
	if len(lines) < 600 {
		t.Fatalf("critical replies lost during compaction: got %d lines", len(lines))
	}
}

func BenchmarkNativeEventPipeProgressBacklog(b *testing.B) {
	for n := 0; n < b.N; n++ {
		q := &nativeEventPipe{}
		for i := 0; i < 600; i++ {
			q.push(criticalEvent("reply", i))
		}
		for i := 0; i < 5000; i++ {
			q.push(progressEvent(fmt.Sprintf("task-%d", i%20), i))
		}
		drainAll(q)
	}
}
