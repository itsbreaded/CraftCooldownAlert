package main

import "testing"

func TestScrollRange(t *testing.T) {
	for _, count := range []int{0, 7, 8, 13, 24, 100, 500} {
		last := max(0, count-visibleRows)
		top, size := thumb(count, last)
		if int(top+size) != trackY+trackHeight || rowAt(count, -100) != 0 || rowAt(count, trackY+trackHeight) != last {
			t.Fatalf("unreachable endpoint at %d", count)
		}
		if count < 100 {
			for i := 0; i <= last; i++ {
				y, _ := thumb(count, i)
				if rowAt(count, int(y)) != i {
					t.Fatalf("count %d offset %d", count, i)
				}
			}
		}
	}
}
