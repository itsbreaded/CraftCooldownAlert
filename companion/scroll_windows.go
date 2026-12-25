package main

import "github.com/lxn/win"

const (
	trackX      = 807
	trackY      = rowsY + 5
	trackHeight = visibleRows*rowHeight - 10
)

var (
	firstRow, wheelDelta int
	dragging             bool
	grabY                int
)

// Map the full range of row offsets to the space the thumb can travel.
func thumb(count, first int) (int32, int32) {
	if count <= visibleRows {
		return trackY, trackHeight
	}
	size := max(28, trackHeight*visibleRows/count)
	travel := trackHeight - size
	last := count - visibleRows
	return int32(trackY + (first*travel+last/2)/last), int32(size)
}

func rowAt(count, y int) int {
	if count <= visibleRows {
		return 0
	}
	_, size := thumb(count, 0)
	travel := trackHeight - int(size)
	offset := min(max(0, y-trackY), travel)
	return (offset*(count-visibleRows) + travel/2) / travel
}

func scrollTo(row int) {
	next := max(0, min(row, len(timers)-visibleRows))
	if firstRow != next {
		pinnedID = ""
		detailRow = -1
		firstRow = next
		win.InvalidateRect(mainWindow, nil, false)
	}
}

func scrollInput(msg uint32, w, l uintptr) bool {
	if msg == win.WM_CAPTURECHANGED && dragging {
		dragging = false
		win.InvalidateRect(mainWindow, nil, false)
		return true
	}
	if len(timers) <= visibleRows {
		return false
	}
	x, y := int(int16(l)), int(int16(l>>16))
	switch msg {
	case win.WM_MOUSEWHEEL:
		wheelDelta += int(int16(w >> 16))
		scrollTo(firstRow - wheelDelta/120)
		wheelDelta %= 120
	case win.WM_LBUTTONDOWN:
		if x < trackX-6 || x >= trackX+14 || y < trackY || y >= trackY+trackHeight {
			return false
		}
		top, size := thumb(len(timers), firstRow)
		if y < int(top) || y >= int(top+size) {
			scrollTo(rowAt(len(timers), y-int(size)/2))
			top, _ = thumb(len(timers), firstRow)
		}
		grabY = y - int(top)
		dragging = true
		win.SetCapture(mainWindow)
		win.InvalidateRect(mainWindow, nil, false)
	case win.WM_MOUSEMOVE, win.WM_LBUTTONUP:
		if !dragging {
			return false
		}
		scrollTo(rowAt(len(timers), y-grabY))
		if msg == win.WM_LBUTTONUP {
			win.ReleaseCapture()
		}
	default:
		return false
	}
	return true
}

func scrollKey(key uintptr) bool {
	if len(timers) <= visibleRows {
		return false
	}
	switch key {
	case win.VK_UP:
		scrollTo(firstRow - 1)
	case win.VK_DOWN:
		scrollTo(firstRow + 1)
	case win.VK_HOME:
		scrollTo(0)
	case win.VK_END:
		scrollTo(len(timers))
	case win.VK_PRIOR:
		scrollTo(firstRow - visibleRows)
	case win.VK_NEXT:
		scrollTo(firstRow + visibleRows)
	default:
		return false
	}
	return true
}
