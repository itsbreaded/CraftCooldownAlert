#include "update.h"
#include <shellapi.h>
#include <thread>
#include <windowsx.h>
using namespace std;
using namespace cca;

namespace {
constexpr auto title = L"Craft Cooldown Alert", windowClass = L"CraftCooldownAlert.Go";
constexpr auto prefs = L"Software\\CraftCooldownAlert",
               runKey = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", entry = L"CraftCooldownAlert";
constexpr int width = 856;
enum Id {
    Update = 100,
    Minimize,
    Close,
    Test,
    Refresh,
    Picker,
    Startup,
    Tray,
    View,
    Dismiss,
    Region = 120,
    Rule = 125,
    Faction = 130,
    Cancel = 135,
    Apply
};
enum Timer { Tick = 1, Reload, Deadline, Prices, Updates, HidePopup, WatchRetry };
constexpr UINT trayMsg = WM_APP + 1, openMsg = WM_APP + 2, resultMsg = WM_APP + 3;
UINT shellRestart;
HWND dashboard, popup;
NOTIFYICONDATAW icon{};
bool trayOK, startup, toTray = true, picking, changing, checking, fetching, stale, readFailed, dirty,
                      historyFailed, pinned;
int height, first, detail = -1, grab = -1, wheel;
wstring root, accounts, historyFile, headline, body;
Save dataSet;
History history;
House house, choice;
Market market;
Seconds lastFetch;
HANDLE watch = INVALID_HANDLE_VALUE;
HFONT fonts[5];
enum Font { Small, Normal, Bold, Large, Symbol };
constexpr int bg = 0x10151e, panel = 0x19212e, border = 0x2a3647, primary = 0xf1f6fc, secondary = 0xa5b4c9,
              mint = 0x69e3bd, gold = 0xffd483, red = 0xff9494, green = 0x153c37;
COLORREF color(int rgb) { return RGB(rgb >> 16, rgb >> 8, rgb); }
void box(HDC dc, int x, int y, int w, int h, int fill, int edge = -1, int radius = 0) {
    SelectObject(dc, GetStockObject(DC_BRUSH));
    SelectObject(dc, GetStockObject(DC_PEN));
    SetDCBrushColor(dc, color(fill));
    SetDCPenColor(dc, color(edge < 0 ? fill : edge));
    RoundRect(dc, x, y, x + w, y + h, radius, radius);
}
void label(HDC dc, int x, int y, int w, const wstring &s, int ink = primary, int font = Normal,
           UINT align = DT_LEFT) {
    SelectObject(dc, fonts[font]);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, color(ink));
    RECT r{x, y - 17, x + w, y + 17};
    DrawTextW(dc, s.c_str(), -1, &r, DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS | DT_NOPREFIX | align);
}
wstring timestamp(Seconds sec, bool year = false) {
    tm t{};
    if (sec <= 0 || localtime_s(&t, &sec))
        return L"--";
    wchar_t buf[64];
    wcsftime(buf, 64, year ? L"%b %d, %Y    %#I:%M %p" : L"%b %d, %#I:%M %p", &t);
    return buf;
}
wstring countdown(Seconds d) {
    wchar_t b[48];
    swprintf_s(b, L"%02lld:%02lld:%02lld", d / 3600, d / 60 % 60, d % 60);
    return b;
}
int countRows() { return int(dataSet.rows.size()); }
Scroll scroll() { return {countRows(), first}; }
void redraw() { InvalidateRect(dashboard, nullptr, FALSE); }
void clearDetail() {
    detail = -1;
    pinned = false;
}
void scrollTo(int row) {
    first = clamp(row, 0, max(0, countRows() - visibleRows));
    clearDetail();
    redraw();
}
void profitPanel(HDC dc) {
    if (detail < 0 || detail >= countRows())
        return;
    auto &row = dataSet.rows[detail];
    auto r = row.craft;
    if (!r)
        return;
    auto e = market.estimate(r);
    int y =
        rowsY + min((detail - first) * rowHeight, (min(visibleRows, max(3, countRows())) * rowHeight) - 166);
    box(dc, 34, y, 606, 166, 0x0b121b, 0x50677f, 20);
    label(dc, 49, y + 18, 130, row.character, mint, Small);
    label(dc, 185, y + 18, 340, row.name, primary, Bold);
    label(dc, 526, y + 18, 95, L"Lowest listings", secondary, Small, DT_RIGHT);
    auto line = [&](int dy, const Material &m, const wchar_t *heading) {
        if (!m.id)
            return;
        label(dc, 49, y + dy, 108, heading, primary, Small);
        label(dc, 185, y + dy, 288, to_wstring(m.qty) + L" × " + m.name, secondary, Small);
        auto price = market.unit(m.id);
        label(dc, 470, y + dy, 151, price ? coins(price * m.qty) : L"--", primary, Small, DT_RIGHT);
    };
    line(46, r->output, L"Sale");
    line(69, r->inputs[0], L"Reagents");
    line(92, r->inputs[1], L"");
    label(dc, 185, y + 115, 250,
          market.fee ? L"Auction fee (" + to_wstring(market.fee) + L"%)" : L"Auction fee", secondary, Small);
    label(dc, 470, y + 115, 151, e.sale ? coins(e.cut) : L"--", primary, Small, DT_RIGHT);
    box(dc, 185, y + 130, 436, 1, border);
    label(dc, 49, y + 147, 130, pinned ? L"Click to close" : L"Click to pin", secondary, Small);
    label(dc, 185, y + 147, 215, e.valid ? L"Materials: " + coins(e.cost) : L"Price unavailable", secondary,
          Small);
    label(dc, 400, y + 147, 221, e.valid ? L"Net: " + coins(e.net()) : L"--", e.net() < 0 ? red : mint, Bold,
          DT_RIGHT);
}
void paint(HDC dc, bool alert) {
    box(dc, 0, 0, alert ? 430 : width, alert ? 170 : height, bg);
    if (alert) {
        label(dc, 20, 31, 390, headline, mint, Bold);
        label(dc, 20, 72, 390, body);
        return;
    }
    auto now = time(nullptr);
    label(dc, 26, 26, 23, L"\uE823", mint, Symbol);
    label(dc, 54, 26, 190, title, primary, Bold);
    label(dc, 247, 26, 120, L"v" + wide(APP_VERSION), secondary, Small);
    box(dc, 0, 51, width, 1, border);
    label(dc, 27, 91, 340, L"Cooldowns", primary, Large);
    int ready = 0;
    for (auto &row : dataSet.rows)
        if (row.ready <= now)
            ready++;
    label(dc, 29, 125, 80, to_wstring(ready) + L" ready", mint);
    box(dc, 102, 118, 1, 14, border);
    label(dc, 116, 125, 200, to_wstring(countRows() - ready) + L" upcoming", secondary);
    auto profits = totals(dataSet.rows, market, now);
    label(dc, 298, 157, 156, L"Ready profit", secondary, Small);
    label(dc, 460, 157, 192, L"All profitable crafts", secondary, Small);
    bool known = profits.missing < countRows();
    label(dc, 298, 182, 156, known ? coins(profits.ready) : L"--", mint, Bold);
    label(dc, 460, 182, 192, known ? coins(profits.all) : L"--", primary, Bold);
    label(dc, 665, 157, 162, L"forever-gold.de", mint, Small, DT_RIGHT);
    wstring status = market.updated ? timestamp(market.updated) : fetching ? L"Updating..." : L"Unavailable";
    if (stale && market.updated)
        status = L"Stale · " + status;
    label(dc, 635, 182, 192, status, stale ? gold : secondary, Small, DT_RIGHT);
    if (picking) {
        label(dc, 29, 243, 148, L"Region", primary, Bold);
        label(dc, 29, 295, 148, L"Realm type", primary, Bold);
        label(dc, 29, 347, 148, L"Auction house", primary, Bold);
        label(dc, 29, 403, 450, L"Prices apply to all tracked characters.", secondary);
    } else {
        box(dc, 28, tableY, 800, height - 96 - tableY, panel, border, 28);
        label(dc, 44, 237, 245, L"Recipe", secondary, Small);
        label(dc, 310, 237, 108, L"Character", secondary, Small);
        label(dc, 424, 237, 85, L"Alerts", secondary, Small);
        label(dc, 515, 237, 134, L"Availability", secondary, Small);
        label(dc, 655, 237, 140, L"Est. profit   ⓘ", secondary, Small);
        box(dc, 44, rowsY, 754, 1, border);
        if (!countRows())
            label(dc, 44, rowsY + 84, 750, L"No saved cooldowns. Check your recipes in /cca and use /reload.",
                  secondary, Normal, DT_CENTER);
        for (int i = first; i < min(first + visibleRows, countRows()); ++i) {
            auto &t = dataSet.rows[i];
            int y = rowsY + (i - first) * rowHeight + 29;
            if (i != first)
                box(dc, 44, y - 29, 754, 1, border);
            label(dc, 44, y, 260, t.name, primary, Bold);
            label(dc, 310, y, 108, t.character, secondary);
            label(dc, 424, y, 22, t.muted ? L"\uE74F" : L"\uEA8F", secondary, Symbol);
            label(dc, 448, y, 65, t.muted ? L"Silent" : L"On", secondary);
            if (t.ready <= now) {
                box(dc, 515, y - 14, 87, 28, green, -1, 28);
                label(dc, 515, y, 87, L"● Ready", mint, Bold, DT_CENTER);
            } else {
                label(dc, 515, y - 10, 137, countdown(t.ready - now), gold, Bold);
                label(dc, 515, y + 11, 137, timestamp(t.ready), secondary, Small);
            }
            auto e = market.estimate(t.craft);
            label(dc, 655, y, 145, e.valid ? coins(e.net()) : L"--",
                  !e.valid      ? secondary
                  : e.net() < 0 ? red
                                : mint,
                  Bold);
        }
        if (countRows() > visibleRows) {
            box(dc, 807, trackY, 8, trackHeight, border, -1, 8);
            box(dc, 807, scroll().top(), 8, scroll().size(), 0x869cb5, -1, 8);
        }
        profitPanel(dc);
    }
    label(dc, 29, height - 62, 421,
          readFailed ? L"Could not read the latest save. Retrying..."
                     : L"Last WoW save    " + timestamp(dataSet.modified, true),
          readFailed ? gold : secondary, Small);
    label(dc, 29, height - 36, 421,
          historyFailed ? L"Unable to save notification history"
                        : L"Use /reload or log out to sync new crafts.",
          historyFailed ? gold : secondary, Small);
}
HWND button(int id) { return GetDlgItem(dashboard, id); }
void drawButton(DRAWITEMSTRUCT &item) {
    auto dc = item.hDC;
    int id = item.CtlID, w = item.rcItem.right;
    wchar_t name[128];
    GetWindowTextW(item.hwndItem, name, 128);
    bool toggle = id == Startup || id == Tray, accent = id == View || id == Test || id == Apply,
         plain = id == Close || id == Minimize;
    bool selected =
        id == Region + choice.region || id == Rule + choice.rule || id == Faction + choice.faction;
    POINT pt;
    GetCursorPos(&pt);
    ScreenToClient(item.hwndItem, &pt);
    bool hover = PtInRect(&item.rcItem, pt) || item.itemState & ODS_FOCUS;
    int fill = accent ? mint : selected ? green : hover ? 0x30415a : plain ? bg : 0x202b3b;
    if (item.itemState & ODS_SELECTED)
        fill = accent ? 0x4bb899 : 0x354b61;
    box(dc, 0, 0, w, 36, bg);
    box(dc, 0, 0, w, 36, fill, hover ? primary : selected ? mint : plain || accent ? fill : 0x374860, 18);
    if (toggle) {
        bool on = id == Startup ? startup : toTray;
        label(dc, 13, 18, w - 64, name, primary, Small);
        box(dc, w - 49, 8, 36, 20, on ? mint : secondary, -1, 20);
        box(dc, w - (on ? 30 : 46), 11, 14, 14, bg, -1, 14);
    } else if (plain)
        label(dc, 0, 18, w, id == Close ? L"\uE8BB" : L"\uE921", secondary, Symbol, DT_CENTER);
    else {
        bool symbol = id == Test || id == Refresh || id == Picker;
        int ink = accent ? bg : selected ? mint : primary;
        if (symbol)
            label(dc, 14, 18, 21,
                  id == Test      ? L"\uEA8F"
                  : id == Refresh ? L"\uE72C"
                                  : L"\uE70D",
                  ink, Symbol);
        label(dc, symbol ? 25 : 0, 18, w - (symbol ? 25 : 0), name, ink, Bold, DT_CENTER);
    }
}
void add(int id, int x, int y, int w, const wchar_t *name, HWND parent = nullptr) {
    auto h = CreateWindowExW(
        0, L"BUTTON", name, WS_CHILD | WS_TABSTOP | BS_OWNERDRAW | (id < Region ? WS_VISIBLE : 0), x, y, w,
        36, parent ? parent : dashboard, HMENU(INT_PTR(id)), GetModuleHandleW(nullptr), nullptr);
    if (!h)
        throw runtime_error("Button creation failed");
}
void controls() {
    add(Update, 550, 7, 190, L"Check for updates");
    add(Minimize, 759, 7, 40, L"Minimize");
    add(Close, 803, 7, 40, L"Close");
    add(Test, 535, 85, 174, L"Test notification");
    add(Refresh, 720, 85, 108, L"Refresh");
    add(Picker, 28, 154, 248, house.label().c_str());
    add(Startup, 457, 0, 200, L"Start with Windows");
    add(Tray, 668, 0, 160, L"Close to tray");
    for (int i = 0; i < 2; i++)
        add(Region + i, 183 + i * 156, 225, 143, regions[i]);
    for (int i = 0; i < 4; i++)
        add(Rule + i, 183 + i * 156, 277, 143, rules[i]);
    for (int i = 0; i < 3; i++)
        add(Faction + i, 183 + i * 156, 329, 143, factions[i]);
    add(Cancel, 495, 385, 143, L"Cancel");
    add(Apply, 651, 385, 143, L"Apply");
    add(View, 20, 113, 156, L"View cooldowns", popup);
    add(Dismiss, 310, 113, 100, L"Dismiss", popup);
}
void layout() {
    int h = rowsY + 1 + clamp(countRows(), 3, visibleRows) * rowHeight + 96;
    if (h != height) {
        height = h;
        SetWindowPos(dashboard, nullptr, 0, 0, width, height, SWP_NOZORDER | SWP_NOMOVE | SWP_NOACTIVATE);
        MoveWindow(button(Startup), 457, h - 65, 200, 36, TRUE);
        MoveWindow(button(Tray), 668, h - 65, 160, 36, TRUE);
    }
    scrollTo(first);
}
void picker(bool show) {
    picking = show;
    choice = house;
    clearDetail();
    for (int i = Region; i <= Apply; ++i)
        if (auto h = button(i))
            ShowWindow(h, show ? SW_SHOWNA : SW_HIDE);
    SetFocus(dashboard);
    redraw();
}

void notify(const wstring &heading, const wstring &text) {
    headline = heading;
    body = text;
    RECT work{};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    SetWindowPos(popup, HWND_TOPMOST, work.right - 446, work.bottom - 186, 430, 170,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW);
    InvalidateRect(popup, nullptr, FALSE);
    MessageBeep(MB_ICONEXCLAMATION);
    SetTimer(dashboard, HidePopup, 20000, nullptr);
}
void wake(Timer timer, Seconds seconds) {
    SetTimer(dashboard, timer, UINT(clamp<Seconds>(seconds, 1, 86400) * 1000), nullptr);
}
void ticking() {
    KillTimer(dashboard, Tick);
    if (IsWindowVisible(dashboard) && !IsIconic(dashboard) && !dataSet.rows.empty() &&
        dataSet.rows.back().ready > time(nullptr))
        wake(Tick, 1);
}
void deadlines() {
    KillTimer(dashboard, Deadline);
    auto now = time(nullptr);
    int count = 0;
    wstring line;
    for (auto &row : dataSet.rows) {
        if (row.ready > now) {
            wake(Deadline, row.ready - now);
            break;
        }
        if (due(row, history, now)) {
            if (++count == 1)
                line = row.character + L" - " + row.name;
            history[row.id] = row.ready;
            dirty = true;
        }
    }
    if (count)
        notify(count == 1 ? L"Crafting ready" : to_wstring(count) + L" cooldowns ready",
               line + (count > 1 ? L" and " + to_wstring(count - 1) + L" more" : L""));
    if (dirty) {
        try {
            saveHistory(historyFile, history);
            dirty = historyFailed = false;
        } catch (...) {
            historyFailed = true;
            wake(Reload, 30);
        }
    }
    ticking();
    redraw();
}
void reload() {
    changing = false;
    KillTimer(dashboard, Reload);
    if (watch == INVALID_HANDLE_VALUE) {
        watch = FindFirstChangeNotificationW(accounts.c_str(), TRUE,
                                             FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_FILE_NAME |
                                                 FILE_NOTIFY_CHANGE_DIR_NAME);
        if (watch == INVALID_HANDLE_VALUE)
            wake(WatchRetry, 10);
    }
    try {
        auto save = loadSave(accounts);
        if (!save.modified && dataSet.modified)
            throw runtime_error("Waiting for save");
        dataSet = move(save);
        readFailed = false;
        layout();
    } catch (...) {
        readFailed = true;
        wake(Reload, 5);
    }
    deadlines();
}
struct Result {
    bool update, manual;
    House selected;
    Market prices;
    string bytes, error;
};
void updateText(const wchar_t *text) {
    SetWindowTextW(button(Update), text);
    InvalidateRect(button(Update), nullptr, FALSE);
}
void request(bool update, bool manual = false) {
    if (update) {
        if (checking)
            return;
        checking = true;
        updateText(L"Checking...");
    } else {
        if (fetching)
            return;
        fetching = true;
        lastFetch = time(nullptr);
        redraw();
    }
    thread([update, manual, selected = house, target = dashboard] {
        auto result = make_unique<Result>();
        result->update = update;
        result->manual = manual;
        result->selected = selected;
        try {
            if (update)
                result->bytes = checkUpdate();
            else
                result->prices = fetchMarket(selected);
        } catch (const exception &e) {
            result->error = e.what();
        }
        auto ptr = result.release();
        if (!PostMessageW(target, resultMsg, 0, LPARAM(ptr)))
            delete ptr;
    }).detach();
}
void finish(unique_ptr<Result> r) {
    if (!r->update) {
        fetching = false;
        if (r->selected != house) {
            request(false);
            return;
        }
        stale = !r->error.empty();
        if (!stale)
            market = move(r->prices);
        wake(Prices, stale ? 300 : 3600);
        redraw();
        return;
    }
    if (!r->bytes.empty()) {
        try {
            install(executable(), r->bytes,
                    arguments(root, !IsWindowVisible(dashboard) || IsIconic(dashboard)));
            PostQuitMessage(0);
            return;
        } catch (const exception &e) {
            r->error = e.what();
        }
    }
    checking = false;
    updateText(!r->error.empty() ? L"Retry update" : r->manual ? L"Up to date" : L"Check for updates");
    if (r->manual && !r->error.empty())
        MessageBoxW(dashboard, wide(r->error).c_str(), title, MB_ICONERROR);
}
void openDashboard() {
    ShowWindow(dashboard, SW_RESTORE);
    SetForegroundWindow(dashboard);
    SetFocus(dashboard);
    ticking();
    redraw();
}
void closeDashboard() {
    if (toTray && trayOK) {
        ShowWindow(dashboard, SW_HIDE);
        ticking();
    } else
        PostQuitMessage(0);
}
LONG setText(const wchar_t *key, const wchar_t *name, const wstring &value) {
    return RegSetKeyValueW(HKEY_CURRENT_USER, key, name, REG_SZ, value.c_str(),
                           DWORD((value.size() + 1) * sizeof(wchar_t)));
}
void command(int id) {
    LONG error = 0;
    switch (id) {
    case Update:
        request(true, true);
        break;
    case Minimize:
        ShowWindow(dashboard, SW_MINIMIZE);
        break;
    case Close:
        closeDashboard();
        break;
    case Test:
        notify(L"Test notification", L"Craft Cooldown Alert is running.");
        break;
    case Refresh:
        reload();
        if (time(nullptr) - lastFetch >= 300)
            request(false);
        break;
    case View:
        openDashboard();
        [[fallthrough]];
    case Dismiss:
        ShowWindow(popup, SW_HIDE);
        KillTimer(dashboard, HidePopup);
        break;
    case Picker:
        picker(!picking);
        break;
    case Cancel:
        picker(false);
        break;
    case Apply:
        if (choice != house) {
            error = setText(prefs, L"AuctionHouse", wide(choice.id()));
            if (error)
                break;
            house = choice;
            market = {};
            stale = false;
            SetWindowTextW(button(Picker), house.label().c_str());
            InvalidateRect(button(Picker), nullptr, FALSE);
            request(false);
        }
        picker(false);
        break;
    case Startup:
        if (startup) {
            error = RegDeleteKeyValueW(HKEY_CURRENT_USER, runKey, entry);
            if (error == ERROR_FILE_NOT_FOUND)
                error = 0;
        } else
            error = setText(runKey, entry, L"\"" + executable() + L"\"" + arguments(root, true));
        if (!error)
            startup = !startup;
        break;
    case Tray: {
        DWORD value = !toTray;
        error = RegSetKeyValueW(HKEY_CURRENT_USER, prefs, L"CloseToTray", REG_DWORD, &value, sizeof(value));
        if (!error)
            toTray = !toTray;
        break;
    }
    default:
        if (id >= Region && id < Region + 2)
            choice.region = id - Region;
        if (id >= Rule && id < Rule + 4)
            choice.rule = id - Rule;
        if (id >= Faction && id < Faction + 3)
            choice.faction = id - Faction;
    }
    if (error)
        MessageBoxW(dashboard, L"Could not save this setting.", title, MB_ICONERROR);
    RedrawWindow(dashboard, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
}
void menu() {
    auto m = CreatePopupMenu();
    AppendMenuW(m, 0, 1, L"Open cooldowns");
    AppendMenuW(m, 0, 2, L"Test notification");
    AppendMenuW(m, 0, 3, L"Exit");
    POINT p;
    GetCursorPos(&p);
    SetForegroundWindow(dashboard);
    int id = TrackPopupMenu(m, TPM_RETURNCMD | TPM_RIGHTBUTTON, p.x, p.y, 0, dashboard, nullptr);
    DestroyMenu(m);
    if (id == 1)
        openDashboard();
    if (id == 2)
        command(Test);
    if (id == 3)
        PostQuitMessage(0);
}
int profitAt(int x, int y) {
    if (picking || x < 645 || x >= 803 || y < rowsY || y >= rowsY + visibleRows * rowHeight)
        return -1;
    int index = first + (y - rowsY) / rowHeight;
    return index < countRows() ? index : -1;
}
void mouse(int x, int y, bool click) {
    if (click)
        SetFocus(dashboard);
    if (!picking && click && countRows() > visibleRows && x >= 801 && x <= 825 && y >= trackY &&
        y < trackY + trackHeight) {
        auto s = scroll();
        if (y < s.top() || y >= s.top() + s.size())
            scrollTo(first + (y < s.top() ? -visibleRows : visibleRows));
        else {
            grab = y - s.top();
            SetCapture(dashboard);
        }
        return;
    }
    if (grab >= 0) {
        scrollTo(scroll().rowAt(y - grab));
        return;
    }
    bool link = x >= 720 && x < 830 && y >= 143 && y < 172;
    int row = profitAt(x, y);
    if (link || row >= 0)
        SetCursor(LoadCursorW(nullptr, IDC_HAND));
    if (link && click)
        ShellExecuteW(dashboard, L"open", L"https://forever-gold.de/en/developers", nullptr, nullptr,
                      SW_SHOWNORMAL);
    if (click) {
        if (pinned && row == detail)
            row = -1;
        pinned = row >= 0;
    } else if (pinned)
        return;
    if (detail != row || click) {
        detail = row;
        redraw();
    }
}
LRESULT CALLBACK dispatch(HWND h, UINT msg, WPARAM w, LPARAM l) {
    if (shellRestart && msg == shellRestart && h == dashboard) {
        trayOK = Shell_NotifyIconW(NIM_ADD, &icon) != 0;
        if (!trayOK)
            openDashboard();
        return 0;
    }
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        auto out = BeginPaint(h, &ps);
        RECT r;
        GetClientRect(h, &r);
        auto dc = CreateCompatibleDC(out);
        auto bmp = CreateCompatibleBitmap(out, r.right, r.bottom);
        auto old = SelectObject(dc, bmp);
        paint(dc, h == popup);
        BitBlt(out, 0, 0, r.right, r.bottom, dc, 0, 0, SRCCOPY);
        SelectObject(dc, old);
        DeleteObject(bmp);
        DeleteDC(dc);
        EndPaint(h, &ps);
        return 0;
    }
    case WM_DRAWITEM:
        drawButton(*reinterpret_cast<DRAWITEMSTRUCT *>(l));
        return TRUE;
    case WM_COMMAND:
        command(LOWORD(w));
        return 0;
    case WM_CLOSE:
        if (h == popup)
            command(Dismiss);
        else
            closeDashboard();
        return 0;
    case WM_NCHITTEST: {
        POINT pt{GET_X_LPARAM(l), GET_Y_LPARAM(l)};
        ScreenToClient(h, &pt);
        return h == dashboard && pt.y < 51 && pt.x < 548 ? HTCAPTION : HTCLIENT;
    }
    case WM_SIZE:
        if (h == dashboard)
            ticking();
        break;
    case WM_MOUSEMOVE:
        if (h == dashboard) {
            TRACKMOUSEEVENT ev{sizeof(ev), TME_LEAVE, h, 0};
            TrackMouseEvent(&ev);
            mouse(GET_X_LPARAM(l), GET_Y_LPARAM(l), false);
        }
        return 0;
    case WM_MOUSELEAVE:
        if (!pinned) {
            clearDetail();
            redraw();
        }
        return 0;
    case WM_LBUTTONDOWN:
        if (h == dashboard)
            mouse(GET_X_LPARAM(l), GET_Y_LPARAM(l), true);
        return 0;
    case WM_LBUTTONUP:
        if (grab >= 0)
            ReleaseCapture();
        return 0;
    case WM_CAPTURECHANGED:
        grab = -1;
        return 0;
    case WM_MOUSEWHEEL:
        if (!picking) {
            wheel += GET_WHEEL_DELTA_WPARAM(w);
            scrollTo(first - 3 * (wheel / WHEEL_DELTA));
            wheel %= WHEEL_DELTA;
        }
        return 0;
    case WM_TIMECHANGE:
    case WM_POWERBROADCAST:
        if (h == dashboard && (msg == WM_TIMECHANGE || w == PBT_APMRESUMEAUTOMATIC)) {
            reload();
            if (time(nullptr) - lastFetch >= 3600)
                request(false);
        }
        return TRUE;
    case trayMsg:
        if (l == WM_LBUTTONUP)
            openDashboard();
        if (l == WM_RBUTTONUP)
            menu();
        return 0;
    case resultMsg:
        finish(unique_ptr<Result>(reinterpret_cast<Result *>(l)));
        return 0;
    case openMsg:
        openDashboard();
        return 0;
    case WM_TIMER:
        switch (w) {
        case Tick:
            redraw();
            break;
        case Reload:
        case WatchRetry:
            KillTimer(dashboard, w);
            reload();
            break;
        case Deadline:
            deadlines();
            break;
        case Prices:
            KillTimer(dashboard, w);
            request(false);
            break;
        case Updates:
            request(true);
            break;
        case HidePopup:
            command(Dismiss);
            break;
        }
        return 0;
    }
    return DefWindowProcW(h, msg, w, l);
}
bool key(WPARAM k) {
    if (k == VK_ESCAPE) {
        if (picking)
            picker(false);
        else {
            clearDetail();
            redraw();
        }
        return true;
    }
    if (picking)
        return false;
    switch (k) {
    case VK_UP:
        scrollTo(first - 1);
        break;
    case VK_DOWN:
        scrollTo(first + 1);
        break;
    case VK_PRIOR:
        scrollTo(first - visibleRows);
        break;
    case VK_NEXT:
        scrollTo(first + visibleRows);
        break;
    case VK_HOME:
        scrollTo(0);
        break;
    case VK_END:
        scrollTo(countRows());
        break;
    default:
        return false;
    }
    return true;
}
int loop() {
    MSG msg{};
    for (;;) {
        bool watching = watch != INVALID_HANDLE_VALUE;
        if (MsgWaitForMultipleObjects(watching ? 1 : 0, &watch, FALSE, INFINITE, QS_ALLINPUT) ==
                WAIT_OBJECT_0 &&
            watching) {
            if (!FindNextChangeNotification(watch)) {
                FindCloseChangeNotification(watch);
                watch = INVALID_HANDLE_VALUE;
            }
            if (!changing) {
                changing = true;
                SetTimer(dashboard, Reload, 400, nullptr);
            }
        }
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT)
                return 0;
            if (msg.message == WM_KEYDOWN && key(msg.wParam))
                continue;
            if (msg.message == WM_KEYDOWN && msg.wParam == VK_TAB) {
                SetFocus(GetNextDlgTabItem(dashboard, GetFocus(), GetKeyState(VK_SHIFT) < 0));
                continue;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
}
wstring env(const wchar_t *name) {
    wchar_t value[32768]{};
    GetEnvironmentVariableW(name, value, 32768);
    return value;
}
void preferences() {
    DWORD n = sizeof(DWORD), val = 1;
    RegGetValueW(HKEY_CURRENT_USER, prefs, L"CloseToTray", RRF_RT_REG_DWORD, nullptr, &val, &n);
    toTray = val != 0;
    n = 0;
    startup =
        RegGetValueW(HKEY_CURRENT_USER, runKey, entry, RRF_RT_REG_SZ, nullptr, nullptr, &n) == 0 && n > 2;
    wchar_t id[128]{};
    n = sizeof(id);
    if (!RegGetValueW(HKEY_CURRENT_USER, prefs, L"AuctionHouse", RRF_RT_REG_SZ, nullptr, id, &n))
        house = House::fromID(utf8(id));
    auto path = root;
    if (path.empty()) {
        path = parentOf(executable());
        while (!path.empty() && !path.ends_with(L"\\_forever_"))
            path = parentOf(path);
        if (path.empty())
            path = env(L"ProgramFiles(x86)") + L"\\World of Warcraft\\_forever_";
    }
    if (path.ends_with(L"\\"))
        path.pop_back();
    accounts = path + L"\\WTF\\Account";
    historyFile = env(L"LOCALAPPDATA") + L"\\CraftCooldownAlert\\notifications.txt";
    history = readHistory(historyFile);
}
HICON clockIcon() {
    DWORD pixels[32 * 32]{}, mask[32]{};
    for (int y = 0; y < 32; y++)
        for (int x = 0; x < 32; x++) {
            int dx = x - 15, dy = y - 15, r = dx * dx + dy * dy;
            if (r <= 225)
                pixels[y * 32 + x] = (r >= 164 || (abs(dx) <= 1 && dy >= -1 && dy <= 10) ||
                                      (abs(dy) <= 1 && dx >= 0 && dx <= 8))
                                         ? 0xff69e3bd
                                         : 0xff162333;
        }
    auto c = CreateBitmap(32, 32, 1, 32, pixels), m = CreateBitmap(32, 32, 1, 1, mask);
    ICONINFO info{TRUE, 0, 0, m, c};
    auto result = CreateIconIndirect(&info);
    DeleteObject(c);
    DeleteObject(m);
    return result;
}
int start(HINSTANCE instance, int argc, wchar_t **argv) {
    bool hidden = false, handoff = false;
    for (int i = 1; i < argc; i++) {
        wstring arg = argv[i];
        if (arg == L"--tray")
            hidden = true;
        else if (arg == L"--handoff")
            handoff = true;
        else {
            wchar_t path[32768];
            auto n = GetFullPathNameW(argv[i], 32768, path, nullptr);
            if (!n || n >= 32768)
                return 1;
            root = path;
        }
    }
    if (!handoff)
        if (auto other = FindWindowW(windowClass, title)) {
            if (!hidden)
                PostMessageW(other, openMsg, 0, 0);
            return 0;
        }
    preferences();
    int sizes[] = {14, 16, 16, 30, 15};
    for (int i = 0; i < 5; i++)
        fonts[i] =
            CreateFontW(-sizes[i], 0, 0, 0, i == Bold || i == Large ? 600 : 400, 0, 0, 0, DEFAULT_CHARSET, 0,
                        0, CLEARTYPE_QUALITY, 0, i == Symbol ? L"Segoe MDL2 Assets" : L"Segoe UI");
    shellRestart = RegisterWindowMessageW(L"TaskbarCreated");
    WNDCLASSW wc{};
    wc.hInstance = instance;
    wc.lpfnWndProc = dispatch;
    wc.lpszClassName = windowClass;
    wc.hIcon = clockIcon();
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    if (!RegisterClassW(&wc))
        return 1;
    RECT work{};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    dashboard = CreateWindowExW(
        WS_EX_APPWINDOW, windowClass, title, WS_POPUP | WS_SYSMENU | WS_MINIMIZEBOX | WS_CLIPCHILDREN,
        (work.left + work.right - width) / 2, max(work.top, (work.top + work.bottom - 760) / 2), width, 529,
        nullptr, nullptr, instance, nullptr);
    popup = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE, windowClass,
                            L"Cooldown notification", WS_POPUP | WS_CLIPCHILDREN, 0, 0, 430, 170, nullptr,
                            nullptr, instance, nullptr);
    if (!dashboard || !popup)
        return 1;
    controls();
    icon.cbSize = sizeof(icon);
    icon.hWnd = dashboard;
    icon.uID = 1;
    icon.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    icon.uCallbackMessage = trayMsg;
    icon.hIcon = wc.hIcon;
    wcscpy_s(icon.szTip, title);
    trayOK = Shell_NotifyIconW(NIM_ADD, &icon) != 0;
    if (handoff && (!trayOK || !acknowledge())) {
        Shell_NotifyIconW(NIM_DELETE, &icon);
        return 1;
    }
    reload();
    if (!hidden || !trayOK)
        openDashboard();
    request(false);
    request(true);
    wake(Updates, 21600);
    int code = loop();
    Shell_NotifyIconW(NIM_DELETE, &icon);
    if (watch != INVALID_HANDLE_VALUE)
        FindCloseChangeNotification(watch);
    return code;
}
} // namespace
int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, LPWSTR, int) {
    int argc;
    auto argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!argv)
        return 1;
    try {
        if (argc == 3 && wstring_view(argv[1]) == L"--verify")
            return verify(APP_VERSION, readFile(executable(), 32 << 20), readFile(argv[2], 64)) ? 0 : 1;
        int code = start(instance, argc, argv);
        LocalFree(argv);
        return code;
    } catch (const exception &e) {
        if (!wcsstr(GetCommandLineW(), L"--handoff") && !wcsstr(GetCommandLineW(), L"--verify"))
            MessageBoxW(nullptr, wide(e.what()).c_str(), title, MB_ICONERROR);
        return 1;
    }
}
