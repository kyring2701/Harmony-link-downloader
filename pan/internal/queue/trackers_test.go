package queue

import (
	"fmt"
	"reflect"
	"testing"
)

func TestNormalizeTrackersDedupeAndFilter(t *testing.T) {
	in := []string{
		"  udp://tracker.example.org:1337/announce  ",
		"http://tracker.example.org/announce",
		"udp://tracker.example.org:1337/announce", // 重复
		"https://tracker.example.org/announce\nhttp://tracker2.example.org/announce",
		"http://tracker2.example.org/announce", // 多行解析后的重复
		"ws://tracker.example.org/announce",    // 未编译 WebRTC，忽略
		"not a tracker",
		"udp://",
		"",
		"  ",
	}
	want := []string{
		"udp://tracker.example.org:1337/announce",
		"http://tracker.example.org/announce",
		"https://tracker.example.org/announce",
		"http://tracker2.example.org/announce",
	}
	got := NormalizeTrackers(in)
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("NormalizeTrackers = %#v, want %#v", got, want)
	}
}

func TestNormalizeTrackersCap(t *testing.T) {
	many := make([]string, 0, maxTaskTrackers+20)
	for i := 0; i < maxTaskTrackers+20; i++ {
		many = append(many, fmt.Sprintf("udp://t%d.example.org:1337/announce", i))
	}
	if got := len(NormalizeTrackers(many)); got != maxTaskTrackers {
		t.Fatalf("len = %d, want %d", got, maxTaskTrackers)
	}
}

func TestNormalizeTrackersEmpty(t *testing.T) {
	if got := NormalizeTrackers(nil); len(got) != 0 {
		t.Fatalf("nil -> %#v, want empty", got)
	}
}
