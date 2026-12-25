package main

import (
	"fmt"
	"time"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
)

// Colors here use RGB, converted to Win32 COLORREF at the GDI boundary.
const (
	canvas    = 0x10151e
	panel     = 0x19212e
	border    = 0x2a3647
	primary   = 0xf1f6fc
	secondary = 0xa5b4c9
	mint      = 0x69e3bd
	width     = 856
	rowHeight = 58
	barHeight = 51
)

var (
	gdi                                = windows.NewLazySystemDLL("gdi32.dll")
	brushColor                         = gdi.NewProc("SetDCBrushColor")
	penColor                           = gdi.NewProc("SetDCPenColor")
	buttons                            = map[win.HWND]*action{}
	buttonProc                         = windows.NewCallback(handleButton)
	previous, next                     win.HWND
	hover                              win.HWND
	small, normal, bold, large, symbol win.HFONT
	height                             int32
)

func rgb(c int) win.COLORREF { return win.COLORREF(c&0xff00 | c>>16 | (c&255)<<16) }

type surface win.HDC

func (d surface) box(x, y, w, h, r int32, fill, stroke int) {
	dc := win.HDC(d)
	win.SelectObject(dc, win.GetStockObject(win.DC_BRUSH))
	win.SelectObject(dc, win.GetStockObject(win.DC_PEN))
	brushColor.Call(uintptr(dc), uintptr(rgb(fill)))
	penColor.Call(uintptr(dc), uintptr(rgb(stroke)))
	win.RoundRect(dc, x, y, x+w, y+h, r*2, r*2)
}

func (d surface) label(s string, x, y, w, h int32, f win.HFONT, color int, align uint32) {
	dc := win.HDC(d)
	win.SelectObject(dc, win.HGDIOBJ(f))
	win.SetTextColor(dc, rgb(color))
	rect := win.RECT{Left: x, Top: y, Right: x + w, Bottom: y + h}
	win.DrawTextEx(dc, str(s), -1, &rect, win.DT_SINGLELINE|win.DT_VCENTER|win.DT_NOPREFIX|win.DT_END_ELLIPSIS|align, nil)
}

// Paint off-screen so a ticking countdown never exposes an empty frame.
func buffered(dc win.HDC, w, h int32, draw func(surface)) {
	mem := win.CreateCompatibleDC(dc)
	bitmap := win.CreateCompatibleBitmap(dc, w, h)
	old := win.SelectObject(mem, win.HGDIOBJ(bitmap))
	win.SetBkMode(mem, win.TRANSPARENT)
	draw(surface(mem))
	win.BitBlt(dc, 0, 0, w, h, mem, 0, 0, win.SRCCOPY)
	win.SelectObject(mem, old)
	win.DeleteObject(win.HGDIOBJ(bitmap))
	win.DeleteDC(mem)
}

type action struct {
	id         int
	name, icon string
	original   uintptr
}

func button(parent win.HWND, id int, name, icon string, x, y, w int32) win.HWND {
	h := win.CreateWindowEx(0, str("BUTTON"), str(name), win.WS_CHILD|win.WS_VISIBLE|win.WS_TABSTOP|win.BS_OWNERDRAW, x, y, w, 36, parent, win.HMENU(id), instance, nil)
	a := &action{id: id, name: name, icon: icon}
	buttons[h] = a
	a.original = win.SetWindowLongPtr(h, win.GWLP_WNDPROC, buttonProc)
	return h
}

func handleButton(h win.HWND, msg uint32, w, l uintptr) uintptr {
	switch msg {
	case win.WM_MOUSEMOVE:
		if hover != h {
			hover = h
			track := win.TRACKMOUSEEVENT{DwFlags: win.TME_LEAVE, HwndTrack: h}
			track.CbSize = uint32(unsafe.Sizeof(track))
			win.TrackMouseEvent(&track)
			win.InvalidateRect(h, nil, false)
		}
	case win.WM_MOUSELEAVE:
		if hover == h {
			hover = 0
		}
		win.InvalidateRect(h, nil, false)
	case win.WM_SETCURSOR:
		win.SetCursor(win.LoadCursor(0, win.MAKEINTRESOURCE(win.IDC_HAND)))
		return 1
	}
	return win.CallWindowProc(buttons[h].original, h, msg, w, l)
}

func drawButton(h win.HWND) {
	a := buttons[h]
	if a == nil {
		return
	}
	var rect win.RECT
	win.GetClientRect(h, &rect)
	dc := win.GetDC(h)
	defer win.ReleaseDC(h, dc)
	w := rect.Right
	buffered(dc, w, 36, func(d surface) {
		d.box(0, 0, w, 36, 0, canvas, canvas)
		bg, fg, line := 0x202b3b, primary, 0x344258
		chrome := a.id == minID || a.id == closeID
		accent := a.id == testID || a.id == openID
		if chrome {
			bg, fg, line = canvas, secondary, canvas
		}
		if accent {
			bg, fg, line = mint, canvas, mint
		}
		if hover == h {
			bg, line, fg = 0x304056, 0x304056, primary
			if accent {
				bg, line, fg = 0x93f5d7, 0x93f5d7, canvas
			}
			if a.id == closeID {
				bg, line = 0xce435b, 0xce435b
			}
		}
		if win.SendMessage(h, win.BM_GETSTATE, 0, 0)&win.BST_PUSHED != 0 {
			bg, line, fg = 0x384c64, 0x384c64, primary
		}
		if win.GetFocus() == h {
			line = primary
		}
		if !win.IsWindowEnabled(h) {
			fg = 0x627089
		}
		d.box(0, 0, w, 36, 8, bg, line)
		if a.id == startupID || a.id == trayID {
			enabled := startWithWindows
			if a.id == trayID {
				enabled = closeToTray
			}
			track, knob, x := 0x53637a, primary, w-46
			if enabled {
				track, knob, x = mint, canvas, w-30
			}
			d.label(a.name, 13, 0, w-65, 36, small, fg, 0)
			d.box(w-49, 8, 36, 20, 10, track, track)
			d.box(x, 11, 14, 14, 7, knob, knob)
			return
		}
		if chrome {
			d.label(a.icon, 0, 0, w, 36, symbol, fg, win.DT_CENTER)
			return
		}
		offset := int32(0)
		if a.icon != "" {
			d.label(a.icon, 12, 0, 20, 36, symbol, fg, win.DT_CENTER)
			offset = 22
		}
		d.label(a.name, offset, 0, w-offset, 36, bold, fg, win.DT_CENTER)
	})
}

func layout() {
	small, normal, bold, large = font(14, 500), font(16, 400), font(16, 600), font(30, 600)
	icons := win.LOGFONT{LfHeight: -15, LfQuality: 5}
	copy(icons.LfFaceName[:], windows.StringToUTF16("Segoe MDL2 Assets"))
	symbol = win.CreateFontIndirect(&icons)
	button(mainWindow, testID, "Test notification", "\uea8f", 535, 85, 174)
	button(mainWindow, refreshID, "Refresh", "\ue72c", 720, 85, 108)
	updateButton = button(mainWindow, updateID, "Check for updates", "", 550, 7, 190)
	button(mainWindow, minID, "Minimize", "\ue921", 760, 7, 40)
	button(mainWindow, closeID, "Close", "\ue8bb", 804, 7, 40)
	startupButton = button(mainWindow, startupID, "Start with Windows", "", 457, 0, 200)
	trayButton = button(mainWindow, trayID, "Close to tray", "", 668, 0, 160)
	updateSwitch(startupButton, startWithWindows)
	updateSwitch(trayButton, closeToTray)
	previous = button(mainWindow, prevID, "Back", "", 620, 0, 68)
	next = button(mainWindow, nextID, "Next", "", 760, 0, 68)
	button(popup, openID, "View cooldowns", "", 20, 113, 156)
	button(popup, dismissID, "Dismiss", "", 310, 113, 100)
}

func render() {
	pages := max(1, (len(timers)+pageSize-1)/pageSize)
	page = min(max(0, page), pages-1)
	newHeight := tableBottom() + 96
	if pages > 1 {
		newHeight += 46
	}
	if newHeight != height {
		height = newHeight
		win.SetWindowPos(mainWindow, 0, 0, 0, width, height, win.SWP_NOMOVE|win.SWP_NOZORDER|win.SWP_NOACTIVATE)
		for i, h := range []win.HWND{previous, next} {
			win.SetWindowPos(h, 0, 620+int32(i)*140, height-126, 68, 36, win.SWP_NOZORDER|win.SWP_NOACTIVATE)
		}
		win.SetWindowPos(startupButton, 0, 457, height-65, 200, 36, win.SWP_NOZORDER|win.SWP_NOACTIVATE)
		win.SetWindowPos(trayButton, 0, 668, height-65, 160, 36, win.SWP_NOZORDER|win.SWP_NOACTIVATE)
	}
	if pages > 1 {
		win.ShowWindow(previous, win.SW_SHOW)
		win.ShowWindow(next, win.SW_SHOW)
		win.EnableWindow(previous, page > 0)
		win.EnableWindow(next, page+1 < pages)
	} else {
		win.ShowWindow(previous, win.SW_HIDE)
		win.ShowWindow(next, win.SW_HIDE)
	}
	win.InvalidateRect(mainWindow, nil, false)
}

func paint(h win.HWND) {
	var ps win.PAINTSTRUCT
	dc := win.BeginPaint(h, &ps)
	defer win.EndPaint(h, &ps)
	var r win.RECT
	win.GetClientRect(h, &r)
	if r.Right == 0 || r.Bottom == 0 {
		return
	}
	buffered(dc, r.Right, r.Bottom, func(d surface) {
		d.box(0, 0, r.Right, r.Bottom, 0, canvas, border)
		if h == popup {
			d.label(alertTitle, 20, 15, 390, 30, bold, mint, 0)
			d.label(alertText, 20, 49, 390, 46, normal, primary, 0)
			return
		}
		d.dashboard()
	})
}

func tableBottom() int32 {
	return int32(200 + min(pageSize, max(3, len(timers)))*rowHeight)
}

func (d surface) dashboard() {
	now := time.Now().Unix()
	ready := 0
	for _, t := range timers {
		if t.ready <= now {
			ready++
		}
	}
	d.label("\ue823", 23, 0, 24, barHeight, symbol, mint, win.DT_CENTER)
	d.label(title, 54, 0, 195, barHeight, bold, primary, 0)
	d.label("v"+version, 247, 0, 210, barHeight, small, secondary, 0)
	d.box(0, barHeight, width, 1, 0, border, border)
	d.label("Cooldowns", 27, 70, 380, 40, large, primary, 0)
	d.label(fmt.Sprintf("%d ready", ready), 29, 113, 70, 23, normal, mint, 0)
	d.label(fmt.Sprintf("%d upcoming", len(timers)-ready), 116, 113, 180, 23, normal, secondary, 0)
	d.box(102, 119, 1, 14, 0, border, border)
	d.box(28, 157, 800, tableBottom()-157, 14, panel, border)
	for i, s := range []string{"Recipe", "Character", "Alerts", "Availability"} {
		d.label(s, []int32{48, 340, 526, 667}[i], 158, 142, 40, small, secondary, 0)
	}
	for i := 0; i < pageSize; i++ {
		idx := page*pageSize + i
		if idx >= len(timers) {
			break
		}
		t := timers[idx]
		y := int32(199 + i*rowHeight)
		d.box(44, y, 768, 1, 0, border, border)
		d.label(t.recipe, 48, y, 278, rowHeight, bold, primary, 0)
		d.label(t.character, 340, y, 170, rowHeight, normal, secondary, 0)
		icon, mode := "\uea8f", "On"
		if t.muted {
			icon, mode = "\ue74f", "Silent"
		}
		d.label(icon, 526, y, 19, rowHeight, symbol, secondary, 0)
		d.label(mode, 551, y, 104, rowHeight, normal, secondary, 0)
		if left := t.ready - now; left <= 0 {
			d.box(667, y+15, 87, 28, 14, 0x153d37, 0x153d37)
			d.box(681, y+26, 7, 7, 4, mint, mint)
			d.label("Ready", 695, y, 58, rowHeight, bold, mint, 0)
		} else {
			d.label(fmt.Sprintf("%02d:%02d:%02d", left/3600, left/60%60, left%60), 667, y+6, 144, 24, bold, 0xffcd78, 0)
			d.label(time.Unix(t.ready, 0).Format("Jan 2, 3:04 PM"), 667, y+30, 144, 20, small, secondary, 0)
		}
	}
	if len(timers) == 0 {
		d.label("No saved cooldowns", 28, 239, 800, 32, bold, primary, win.DT_CENTER)
		d.label("Log in to a tracked character and use /reload.", 28, 274, 800, 24, normal, secondary, win.DT_CENTER)
	}
	d.label(status, 29, height-76, 420, 26, small, secondary, 0)
	d.label("Use /reload or log out to sync new crafts.", 29, height-49, 420, 24, small, secondary, 0)
	if len(timers) > pageSize {
		d.label(fmt.Sprintf("%d / %d", page+1, (len(timers)+pageSize-1)/pageSize), 688, height-126, 72, 36, small, secondary, win.DT_CENTER)
	}
}
