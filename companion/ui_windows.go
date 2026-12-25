package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"time"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
)

const (
	title       = "Craft Cooldown Alert"
	className   = "CraftCooldownAlert.Go"
	trayMsg     = win.WM_APP + 1
	openMsg     = win.WM_APP + 2
	visibleRows = 7
)
const (
	openID = 100 + iota
	testID
	exitID
	refreshID
	dismissID
	minID
	closeID
	startupID
	trayID
	updateID
	marketID
	applyMarketID
	cancelMarketID
)

var (
	instance = win.GetModuleHandle(nil)
	user32   = windows.NewLazySystemDLL("user32.dll")

	appendMenu                    = user32.NewProc("AppendMenuW")
	taskbar                       = win.RegisterWindowMessage(str("TaskbarCreated"))
	tray                          win.NOTIFYICONDATA
	mainWindow, popup             win.HWND
	status, alertTitle, alertText string
	timers                        []cooldown
	accounts, historyPath         string
	sent                          history
	dirty                         bool
)

func str(s string) *uint16 { p, _ := windows.UTF16PtrFromString(s); return p }
func font(height, weight int32) win.HFONT {
	f := win.LOGFONT{LfHeight: -height, LfWeight: weight, LfQuality: 5}
	copy(f.LfFaceName[:], windows.StringToUTF16("Segoe UI"))
	return win.CreateFontIndirect(&f)
}

func clockIcon() win.HICON {
	var pixels [32 * 32]uint32
	var mask [32]uint32
	for i := range pixels {
		x, y := i%32-16, i/32-16
		r := x*x + y*y
		switch {
		case r > 225:
			continue
		case r >= 144:
			pixels[i] = 0xffffcc50
		case (x >= -1 && x <= 1 && y >= -9 && y <= 1) || (x >= 0 && x <= 7 && y >= x/2-1 && y <= x/2+1):
			pixels[i] = 0xffffffff
		default:
			pixels[i] = 0xff152947
		}
	}
	color := win.CreateBitmap(32, 32, 1, 32, unsafe.Pointer(&pixels[0]))
	mono := win.CreateBitmap(32, 32, 1, 1, unsafe.Pointer(&mask[0]))
	defer win.DeleteObject(win.HGDIOBJ(color))
	defer win.DeleteObject(win.HGDIOBJ(mono))
	return win.CreateIconIndirect(&win.ICONINFO{FIcon: 1, HbmColor: color, HbmMask: mono})
}

func notify(subject, message string) bool {
	alertTitle, alertText = subject, message
	win.InvalidateRect(popup, nil, false)
	var monitor win.MONITORINFO
	monitor.CbSize = uint32(unsafe.Sizeof(monitor))
	win.GetMonitorInfo(win.MonitorFromWindow(mainWindow, win.MONITOR_DEFAULTTONEAREST), &monitor)
	work := monitor.RcWork
	win.SetWindowPos(popup, win.HWND_TOPMOST, work.Right-448, work.Bottom-190, 430, 170, win.SWP_NOACTIVATE|win.SWP_SHOWWINDOW)
	win.SetTimer(popup, 1, 20000, 0)
	win.MessageBeep(win.MB_ICONEXCLAMATION)
	return win.IsWindowVisible(popup)
}

func refresh() {
	list, saved, err := load(accounts)
	if err != nil {
		if os.IsNotExist(err) {
			status = "Waiting for a WoW save"
		} else {
			status = "Could not read the latest save. Retrying..."
		}
		return
	}
	timers = list
	status = "Last WoW save    " + saved.Format("Jan 2, 2006    3:04 PM")
	if sent == nil {
		sent, err = readHistory(historyPath)
		if err != nil {
			status = "Could not read notification history"
			return
		}
	}
	due := sent.due(timers, time.Now().Unix())
	if len(due) > 0 {
		msg := due[0].character + " - " + due[0].recipe
		if len(due) > 1 {
			msg += fmt.Sprintf(" and %d more", len(due)-1)
		}
		if notify("Crafting ready", msg) {
			for _, t := range due {
				sent[t.id] = t.ready
			}
			dirty = true
		}
	}
	if dirty {
		dirty = sent.save(historyPath) != nil
		if dirty {
			status = "Could not save notification history. Retrying..."
		}
	}
}

func openDashboard() {
	win.ShowWindow(popup, win.SW_HIDE)
	refresh()
	render()
	win.ShowWindow(mainWindow, win.SW_RESTORE)
	win.SetForegroundWindow(mainWindow)
}

func trayMenu() {
	menu := win.CreatePopupMenu()
	defer win.DestroyMenu(menu)
	for i, s := range []string{"Open cooldowns", "Test notification", "Exit"} {
		appendMenu.Call(uintptr(menu), 0, uintptr(openID+i), uintptr(unsafe.Pointer(str(s))))
	}
	var p win.POINT
	win.GetCursorPos(&p)
	win.SetForegroundWindow(mainWindow)
	win.TrackPopupMenu(menu, win.TPM_RIGHTBUTTON, p.X, p.Y, 0, mainWindow, nil)
	win.PostMessage(mainWindow, win.WM_NULL, 0, 0)
}

func proc(h win.HWND, msg uint32, w, l uintptr) uintptr {
	if h == mainWindow && !choosing && scrollInput(msg, w, l) {
		return 0
	}
	if h == mainWindow && !choosing && (msg == win.WM_MOUSEMOVE || msg == win.WM_MOUSELEAVE || msg == win.WM_LBUTTONDOWN) {
		pricePointer(msg, l)
	}
	switch msg {
	case marketMsg:
		receivePrices()
	case win.WM_NCHITTEST:
		if h == mainWindow {
			p := win.POINT{X: int32(int16(l)), Y: int32(int16(l >> 16))}
			win.ScreenToClient(h, &p)
			if p.Y >= 0 && p.Y < barHeight && p.X < 548 {
				return win.HTCAPTION
			}
		}
		return win.DefWindowProc(h, msg, w, l)
	case win.WM_ERASEBKGND:
		return 1
	case win.WM_PAINT:
		paint(h)
	case win.WM_DRAWITEM:
		drawButton(win.GetDlgItem(h, int32(w)))
		return 1
	case win.WM_CLOSE:
		if h == mainWindow && !closeToTray {
			win.PostQuitMessage(0)
		} else {
			win.ShowWindow(h, win.SW_HIDE)
		}
	case taskbar:
		win.Shell_NotifyIcon(win.NIM_ADD, &tray)
	case openMsg:
		openDashboard()
	case trayMsg:
		switch l {
		case win.WM_LBUTTONUP:
			openDashboard()
		case win.WM_RBUTTONUP:
			trayMenu()
		}
	case updateMsg:
		finishCheck(w != 0)
	case win.WM_COMMAND:
		if choice, ok := choiceButtons[win.HWND(l)]; ok {
			pending[choice.group] = choice.label
			for b := range choiceButtons {
				win.InvalidateRect(b, nil, false)
			}
			return 0
		}
		switch w & 0xffff {
		case minID:
			win.ShowWindow(h, win.SW_MINIMIZE)
		case closeID:
			win.PostMessage(h, win.WM_CLOSE, 0, 0)
		case marketID:
			showChoices(!choosing)
		case cancelMarketID:
			showChoices(false)
		case applyMarketID:
			saveHouse(newMarket(pending[0], pending[1], pending[2]))
		case updateID:
			checkUpdates(true)
		case startupID:
			toggle(startupButton, &startWithWindows, saveStartup)
		case trayID:
			toggle(trayButton, &closeToTray, saveTray)
		case openID:
			openDashboard()
		case exitID:
			win.PostQuitMessage(0)
		case testID:
			notify("Test notification", "Craft Cooldown Alert is running.")
		case dismissID:
			win.ShowWindow(popup, win.SW_HIDE)
		case refreshID:
			requestPrices()
			refresh()
			render()
		}
	case win.WM_TIMER:
		if h == mainWindow && w == marketTimer {
			requestPrices()
			return 0
		}
		if h == mainWindow && w == updateTimer {
			checkUpdates(false)
			return 0
		}
		if h == popup {
			win.KillTimer(popup, 1)
			win.ShowWindow(popup, win.SW_HIDE)
		} else {
			if w == 1 {
				refresh()
			}
			if win.IsWindowVisible(mainWindow) && !win.IsIconic(mainWindow) {
				if w == 1 {
					render()
				} else if len(timers) > 0 && timers[len(timers)-1].ready >= time.Now().Unix()-1 {
					win.InvalidateRect(mainWindow, nil, false)
				}
			}
		}
	default:
		return win.DefWindowProc(h, msg, w, l)
	}
	return 0
}

func findAccounts() string {
	root := filepath.Join(os.Getenv("ProgramFiles(x86)"), "World of Warcraft", "_forever_")
	exe, _ := os.Executable()
	for dir := filepath.Dir(exe); dir != filepath.Dir(dir); dir = filepath.Dir(dir) {
		if filepath.Base(dir) == "_forever_" {
			root = dir
			break
		}
	}
	if flag.NArg() > 0 {
		root = flag.Arg(0)
	}
	return filepath.Join(root, "WTF", "Account")
}

func main() {
	runtime.LockOSThread()
	startHidden := flag.Bool("tray", false, "Start in the notification area")
	handoff := flag.Bool("handoff", false, "Complete a pending upgrade")
	flag.Parse()
	if existing := win.FindWindow(str(className), str(title)); existing != 0 && !*handoff {
		if !*startHidden {
			win.PostMessage(existing, openMsg, 0, 0)
		}
		return
	}
	accounts = findAccounts()
	historyPath = filepath.Join(os.Getenv("LOCALAPPDATA"), "CraftCooldownAlert", "notifications.txt")

	clock := clockIcon()
	wc := win.WNDCLASSEX{HInstance: instance, LpfnWndProc: windows.NewCallback(proc),
		LpszClassName: str(className), HIcon: clock, HIconSm: clock,
		HCursor: win.LoadCursor(0, win.MAKEINTRESOURCE(win.IDC_ARROW))}
	wc.CbSize = uint32(unsafe.Sizeof(wc))
	if win.RegisterClassEx(&wc) == 0 {
		return
	}
	style := uint32(win.WS_POPUP | win.WS_SYSMENU | win.WS_MINIMIZEBOX | win.WS_CLIPCHILDREN)
	var work win.RECT
	const spiGetWorkArea = 0x30
	win.SystemParametersInfo(spiGetWorkArea, 0, unsafe.Pointer(&work), 0)
	mainWindow = win.CreateWindowEx(win.WS_EX_APPWINDOW, wc.LpszClassName, str(title), style, work.Left+(work.Right-work.Left-width)/2, work.Top+(work.Bottom-work.Top-470)/2, width, 470, 0, 0, instance, nil)
	popup = win.CreateWindowEx(win.WS_EX_TOOLWINDOW|win.WS_EX_TOPMOST, wc.LpszClassName, str("Cooldown notification"), win.WS_POPUP|win.WS_CLIPCHILDREN, 0, 0, 430, 170, 0, 0, instance, nil)
	if mainWindow == 0 || popup == 0 {
		return
	}
	loadPreferences()
	loadHouse()
	layout()
	tray = win.NOTIFYICONDATA{HWnd: mainWindow, UID: 1, UFlags: win.NIF_ICON | win.NIF_MESSAGE | win.NIF_TIP, UCallbackMessage: trayMsg, HIcon: clock}
	tray.CbSize = uint32(unsafe.Sizeof(tray))
	copy(tray.SzTip[:], windows.StringToUTF16(title))
	trayReady := win.Shell_NotifyIcon(win.NIM_ADD, &tray)
	defer win.Shell_NotifyIcon(win.NIM_DELETE, &tray)
	if *handoff && (!trayReady || !acknowledge()) {
		return
	}
	win.SetTimer(mainWindow, updateTimer, uint32(updateInterval/time.Millisecond), 0)
	checkUpdates(false)
	requestPrices()
	win.SetTimer(mainWindow, 1, 10000, 0)
	win.SetTimer(mainWindow, 2, 1000, 0)
	if *startHidden && trayReady {
		refresh()
	} else {
		openDashboard()
	}
	var msg win.MSG
	for win.GetMessage(&msg, 0, 0, 0) > 0 {
		if msg.Message == win.WM_KEYDOWN && (msg.HWnd == mainWindow || win.GetParent(msg.HWnd) == mainWindow) {
			if choosing && msg.WParam == win.VK_ESCAPE {
				showChoices(false)
				continue
			}
			if !choosing && scrollKey(msg.WParam) {
				continue
			}
		}
		if !win.IsDialogMessage(mainWindow, &msg) {
			win.TranslateMessage(&msg)
			win.DispatchMessage(&msg)
		}
	}
}
