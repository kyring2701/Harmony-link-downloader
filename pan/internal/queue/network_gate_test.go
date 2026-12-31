package queue

import (
	"encoding/json"
	"path/filepath"
	"testing"
)

func TestNetworkGateBlocksStartResumeRetryAndAdd(t *testing.T) {
	m := newManager(t, t.TempDir(), t.TempDir(), newRecorder(), nil)
	defer m.Close()
	dir := t.TempDir()
	// 直接注入一个排队任务，验证门禁会暂停它且不启动。
	m.mu.Lock()
	m.tasks["gate-q"] = &Task{ID: "gate-q", Provider: "direct", Name: "q", Status: StatusQueued, SaveDir: dir, Size: -1, Tracking: true}
	m.order = append(m.order, "gate-q")
	m.mu.Unlock()

	m.SetNetworkBlocked(true)
	if !m.NetworkBlocked() {
		t.Fatal("门禁未开启")
	}
	if got := status(m, "gate-q"); got != StatusPaused {
		t.Fatalf("开启门禁后任务应为暂停，得到 %s", got)
	}
	if err := m.Resume("gate-q"); err == nil {
		t.Fatal("门禁中继续应被拒绝")
	}
	m.mu.Lock()
	m.tasks["gate-f"] = &Task{ID: "gate-f", Provider: "direct", Name: "f", Status: StatusFailed, RetryAt: 123, SaveDir: dir, Size: -1}
	m.order = append(m.order, "gate-f")
	m.mu.Unlock()
	if n := m.RetryFailed(); n != 0 {
		t.Fatalf("门禁中重试失败应返回 0，得到 %d", n)
	}
	if _, err := m.Add(AddRequest{Provider: "direct", Source: json.RawMessage("true"), Name: "new", Size: -1}); err == nil {
		t.Fatal("门禁中新建任务应被拒绝")
	}
	// 模拟冷启动：新管理器 Start 前先开启门禁，已有排队任务不得启动。
	m2, err := New(Options{DataDir: t.TempDir(), Defaults: defaultsFor(filepath.Join(t.TempDir(), "dl")), Events: newRecorder()})
	if err != nil {
		t.Fatal(err)
	}
	m2.mu.Lock()
	m2.tasks["cold"] = &Task{ID: "cold", Provider: "direct", Name: "cold", Status: StatusQueued, SaveDir: dir, Size: -1}
	m2.order = append(m2.order, "cold")
	m2.mu.Unlock()
	m2.SetNetworkBlocked(true)
	m2.Start()
	defer m2.Close()
	if got := status(m2, "cold"); got != StatusPaused {
		t.Fatalf("冷启动门禁后排队任务应保持暂停，得到 %s", got)
	}
	m.SetNetworkBlocked(false)
	if err := m.Resume("gate-q"); err != nil {
		t.Fatalf("解除门禁后应允许继续：%v", err)
	}
}
