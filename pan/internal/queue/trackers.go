package queue

import (
	"encoding/json"
	"errors"
	"net/url"
	"strings"
)

// maxTaskTrackers 限制单任务 Tracker 数量，避免任务文件与 announcer 被无限撑大。
const maxTaskTrackers = 100

// NormalizeTrackers 清理用户输入：支持多行/逗号分隔，去首尾空白，去重，只保留 udp/http/https 的 announce 地址。
// ws/wss 未编译 WebRTC，直接忽略；不做任何域名猜测。
func NormalizeTrackers(list []string) []string {
	out := make([]string, 0, len(list))
	seen := make(map[string]bool)
	for _, raw := range list {
		parts := strings.FieldsFunc(raw, func(r rune) bool { return r == '\n' || r == '\r' || r == ',' })
		for _, part := range parts {
			s := strings.TrimSpace(part)
			if s == "" {
				continue
			}
			u, err := url.Parse(s)
			if err != nil || u.Host == "" {
				continue
			}
			switch strings.ToLower(u.Scheme) {
			case "udp", "http", "https":
			default:
				continue
			}
			if seen[s] {
				continue
			}
			seen[s] = true
			out = append(out, s)
			if len(out) >= maxTaskTrackers {
				return out
			}
		}
	}
	return out
}

// SetTaskTrackers 更新某个 BT / 磁力任务的 Tracker 列表（规范化、去重、上限 100）。
// 运行中的任务立即通知引擎热更新；已完成/未开始的任务在下次启动时由 Resolver 读取新列表生效；并落盘持久化。
func (m *Manager) SetTaskTrackers(id string, trackers []string) (TaskView, error) {
	list := NormalizeTrackers(trackers)
	m.mu.Lock()
	t := m.tasks[id]
	if t == nil {
		m.mu.Unlock()
		return TaskView{}, ErrNotFound
	}
	if t.Provider != "torrent" {
		m.mu.Unlock()
		return TaskView{}, errors.New("只有 BT / 磁力任务可以管理 Tracker")
	}
	source := t.Source
	var obj map[string]json.RawMessage
	if err := json.Unmarshal(source, &obj); err == nil && obj != nil {
		if b, err := json.Marshal(list); err == nil {
			obj["trackers"] = b
			if merged, err := json.Marshal(obj); err == nil {
				t.Source = merged
				source = merged
			}
		}
	}
	t.Trackers = append([]string(nil), list...)
	r := m.resolvers[t.Provider]
	view := m.viewLocked(t)
	m.saveLocked()
	m.mu.Unlock()

	if setter, ok := r.(TrackerSetter); ok {
		if err := setter.SetTaskTrackers(source, list); err != nil {
			m.mu.Lock()
			if cur := m.tasks[id]; cur != nil {
				m.events.TaskUpdated(m.viewLocked(cur))
			}
			m.mu.Unlock()
			return view, err
		}
	}
	m.mu.Lock()
	if cur := m.tasks[id]; cur != nil {
		view = m.viewLocked(cur)
		m.events.TaskUpdated(view)
	}
	m.mu.Unlock()
	return view, nil
}
