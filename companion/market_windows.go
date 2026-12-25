package main

import (
	"fmt"
	"time"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows/registry"
)

const (
	marketMsg   = win.WM_APP + 4
	marketTimer = 4
	marketY     = 154
	tableY      = 216
	rowsY       = tableY + 42
	profitX     = 655
)

var (
	houses           = marketChoices()
	selected         = houses[0]
	marketButton     win.HWND
	quote            snapshot
	priceResults     = make(chan snapshot, 1)
	fetching, failed bool
	lastCheck        time.Time
	detailRow        = -1
	pinnedID         string
)

func loadHouse() {
	k, err := registry.OpenKey(registry.CURRENT_USER, preferencesKey, registry.QUERY_VALUE)
	if err != nil {
		return
	}
	defer k.Close()
	id, _, _ := k.GetStringValue("AuctionHouse")
	for _, h := range houses {
		if h.id == id {
			selected = h
			return
		}
	}
}

type choice struct {
	group int
	label string
}

var (
	choosing                  bool
	pending                   [3]string
	choiceButtons             = map[win.HWND]choice{}
	applyButton, cancelButton win.HWND
)

func setupChoices() {
	for group, labels := range options {
		for i, label := range labels {
			b := button(mainWindow, 200+len(choiceButtons), label, "", int32(183+i*156), int32(tableY+9+group*52), 143)
			choiceButtons[b] = choice{group, label}
		}
	}
	applyButton = button(mainWindow, applyMarketID, "Apply", "", 651, tableY+169, 143)
	cancelButton = button(mainWindow, cancelMarketID, "Cancel", "", 495, tableY+169, 143)
	showChoices(false)
}

func showChoices(show bool) {
	choosing = show
	pending = selected.parts
	pinnedID = ""
	detailRow = -1
	mode := int32(win.SW_HIDE)
	if show {
		mode = win.SW_SHOW
	}
	for b := range choiceButtons {
		win.ShowWindow(b, mode)
	}
	win.ShowWindow(applyButton, mode)
	win.ShowWindow(cancelButton, mode)
	if !show && win.IsWindowVisible(mainWindow) {
		win.SetFocus(marketButton)
	}
	win.InvalidateRect(mainWindow, nil, false)
}

func saveHouse(h market) {
	showChoices(false)
	if h == selected {
		return
	}
	k, _, err := registry.CreateKey(registry.CURRENT_USER, preferencesKey, registry.SET_VALUE)
	if err == nil {
		err = k.SetStringValue("AuctionHouse", h.id)
		k.Close()
	}
	if err != nil {
		win.MessageBox(mainWindow, str("Could not save the auction house.\n"+err.Error()), str(title), win.MB_ICONERROR)
		return
	}
	selected = h
	buttons[marketButton].name = h.label
	user32.NewProc("SetWindowTextW").Call(uintptr(marketButton), uintptr(unsafe.Pointer(str(h.label))))
	win.InvalidateRect(marketButton, nil, false)
	quote = snapshot{}
	failed = false
	lastCheck = time.Time{}
	requestPrices()
}

// Only one fetch runs at a time. A market change discards any old response.
func requestPrices() {
	if fetching || time.Since(lastCheck) < 5*time.Minute {
		return
	}
	fetching = true
	lastCheck = time.Now()
	win.InvalidateRect(mainWindow, nil, false)
	go func(id string) {
		s, err := loadMarket(id)
		if err != nil {
			s = snapshot{market: id}
		}
		priceResults <- s
		win.PostMessage(mainWindow, marketMsg, 0, 0)
	}(selected.id)
}

func receivePrices() {
	var s snapshot
	select {
	case s = <-priceResults:
	default:
		return
	}
	fetching = false
	if s.market != selected.id {
		lastCheck = time.Time{}
		requestPrices()
		return
	}
	failed = s.updated == 0
	if !failed {
		quote = s
	}
	delay := time.Hour
	if failed {
		delay = 5 * time.Minute
	}
	win.SetTimer(mainWindow, marketTimer, uint32(delay/time.Millisecond), 0)
	win.InvalidateRect(mainWindow, nil, false)
}

func (d surface) prices(now int64) {
	ready, all := "—", "—"
	label := "Loading listings..."
	if quote.updated > 0 {
		p := quote.total(timers, now)
		if p.missing < len(timers) {
			ready, all = coins(p.ready), coins(p.all)
		}
		label = time.Unix(quote.updated, 0).Format("Jan 2, 3:04 PM")
		if failed || now-quote.updated > 3*3600 {
			label = "Stale · " + label
		}
		if fetching {
			label = "Updating..."
		}
		if p.missing > 0 {
			label += fmt.Sprintf(" · %d missing", p.missing)
		}
	} else if failed {
		label = "Offline · retry in 5 min"
	}
	d.label("Ready profit", 298, 146, 150, 21, small, secondary, 0)
	d.label(ready, 298, 169, 153, 26, bold, mint, 0)
	d.label("All profitable crafts", 459, 146, 157, 21, small, secondary, 0)
	d.label(all, 459, 169, 157, 26, bold, primary, 0)
	d.label("forever-gold.de", 623, 146, 204, 21, small, mint, win.DT_RIGHT)
	d.label(label, 602, 169, 225, 26, small, secondary, win.DT_RIGHT)
}

func pricePointer(msg uint32, l uintptr) {
	row := -1
	x, y := int(int16(l)), int(int16(l>>16))
	if msg == win.WM_LBUTTONDOWN && x >= 709 && x < 829 && y >= 146 && y < 168 {
		win.ShellExecute(mainWindow, str("open"), str("https://forever-gold.de/en"), nil, nil, win.SW_SHOWNORMAL)
	}
	if msg != win.WM_MOUSELEAVE && !dragging && x >= profitX-8 && x < trackX-6 && y >= tableY && y < rowsY && len(timers) > 0 {
		row = -2
	}
	if msg != win.WM_MOUSELEAVE && !dragging && x >= profitX-8 && x < trackX-6 && y >= rowsY && y < rowsY+visibleRows*rowHeight {
		row = (y - rowsY) / rowHeight
		if firstRow+row >= len(timers) {
			row = -1
		}
	}
	if msg == win.WM_LBUTTONDOWN {
		if row >= 0 && pinnedID != timers[firstRow+row].id {
			pinnedID = timers[firstRow+row].id
		} else {
			pinnedID = ""
			row = -1
		}
		win.InvalidateRect(mainWindow, nil, false)
	} else if pinnedID != "" {
		return
	}
	if row == detailRow {
		return
	}
	if row != -1 {
		track := win.TRACKMOUSEEVENT{DwFlags: win.TME_LEAVE, HwndTrack: mainWindow}
		track.CbSize = uint32(unsafe.Sizeof(track))
		win.TrackMouseEvent(&track)
	}
	detailRow = row
	win.InvalidateRect(mainWindow, nil, false)
}

func profitColor(n int64) int {
	if n < 0 {
		return 0xff9595
	}
	if n == 0 {
		return secondary
	}
	return mint
}

func (d surface) breakdown() {
	if detailRow == -2 {
		d.box(285, rowsY, 522, 88, 10, 0x0b121c, 0x496079)
		d.label("Hover a profit to see costs. Click to keep it open.", 302, rowsY+7, 489, 23, bold, primary, 0)
		d.label("Lowest listed sale price minus materials and the auction fee.", 302, rowsY+32, 489, 22, small, secondary, 0)
		d.label("Totals count only profitable crafts with complete prices.", 302, rowsY+54, 489, 22, small, secondary, 0)
		return
	}
	index := firstRow + detailRow
	if detailRow < 0 || index >= len(timers) {
		return
	}
	t := timers[index]
	if pinnedID != "" && pinnedID != t.id {
		pinnedID = ""
		detailRow = -1
		return
	}
	c, ok := crafts[t.key]
	if !ok {
		return
	}
	e := quote.estimate(t.key)
	y := min(int32(rowsY+detailRow*rowHeight), tableBottom()-170)
	d.box(34, y, 606, 166, 12, 0x0b121c, 0x496079)
	d.label(t.character, 49, y+6, 130, 24, small, mint, 0)
	d.label(t.recipe, 185, y+6, 305, 24, bold, primary, 0)
	d.label("Lowest listings", 489, y+6, 132, 24, small, secondary, win.DT_RIGHT)
	d.label("Sale", 49, y+34, 120, 23, small, primary, 0)
	d.label("Reagents", 49, y+57, 120, 23, small, primary, 0)
	if pinnedID != "" {
		d.label("Click to close", 49, y+134, 130, 25, small, secondary, 0)
	}
	line := func(m material, offset int32) {
		unit := quote.prices[m.id]
		amount := "No listing"
		if unit > 0 {
			amount = coins(unit * m.qty)
		}
		name := fmt.Sprintf("%d × %s", m.qty, m.name)
		if m.qty > 1 && unit > 0 {
			name += "  @ " + coins(unit)
		}
		d.label(name, 185, y+offset, 295, 23, small, secondary, 0)
		d.label(amount, 481, y+offset, 140, 23, small, primary, win.DT_RIGHT)
	}
	line(c.output, 34)
	for i, m := range c.inputs {
		line(m, int32(57+i*23))
	}
	if e.sale > 0 {
		d.label(fmt.Sprintf("Auction fee (%d%%)", quote.fee), 185, y+103, 240, 23, small, secondary, 0)
		d.label(coins(e.cut), 450, y+103, 171, 23, small, primary, win.DT_RIGHT)
	}
	d.box(185, y+130, 436, 1, 0, border, border)
	if e.valid {
		d.label("Materials: "+coins(e.cost), 185, y+134, 222, 25, small, secondary, 0)
		d.label("Net: "+coins(e.net), 406, y+134, 215, 25, bold, profitColor(e.net), win.DT_RIGHT)
	} else {
		d.label("No estimate until all prices are available.", 185, y+134, 427, 25, small, secondary, 0)
	}
}
