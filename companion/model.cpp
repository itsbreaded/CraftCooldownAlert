#include "model.h"
#include "json.h"
#include <charconv>
#include <cmath>
#include <cstdio>

namespace cca {
using namespace std;
string utf8(const wstring &w) {
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), int(w.size()), nullptr, 0, nullptr, nullptr);
    string s(n, 0);
    if (n)
        WideCharToMultiByte(CP_UTF8, 0, w.data(), int(w.size()), s.data(), n, nullptr, nullptr);
    return s;
}
wstring wide(string_view s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), nullptr, 0);
    wstring w(n, 0);
    if (n)
        MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), w.data(), n);
    return w;
}
wstring executable() {
    wstring p(32768, 0);
    p.resize(GetModuleFileNameW(nullptr, p.data(), DWORD(p.size())));
    return p;
}
wstring parentOf(const wstring &path) {
    auto i = path.find_last_of(L"\\/");
    return i == wstring::npos ? L"" : path.substr(0, i);
}
string readFile(const wstring &path, size_t limit) {
    HANDLE f = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, 0, nullptr);
    if (f == INVALID_HANDLE_VALUE)
        throw runtime_error("Cannot open file");
    unique_ptr<void, decltype(&CloseHandle)> close(f, CloseHandle);
    LARGE_INTEGER size{};
    if (!GetFileSizeEx(f, &size) || size.QuadPart < 0 || uint64_t(size.QuadPart) > limit)
        throw runtime_error("Unexpected file size");
    string data(size_t(size.QuadPart), 0);
    DWORD n = 0;
    if (!ReadFile(f, data.data(), DWORD(data.size()), &n, nullptr) || n != data.size())
        throw runtime_error("Read failed");
    return data;
}
void writeNew(const wstring &path, string_view data) {
    HANDLE f =
        CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE)
        throw runtime_error("Cannot create file");
    DWORD n = 0;
    bool ok =
        WriteFile(f, data.data(), DWORD(data.size()), &n, nullptr) && n == data.size() && FlushFileBuffers(f);
    CloseHandle(f);
    if (!ok) {
        DeleteFileW(path.c_str());
        throw runtime_error("Write failed");
    }
}

static constexpr Recipe recipes[] = {
    {"mooncloth", L"Mooncloth", {14342, L"Mooncloth", 1}, {{14256, L"Felcloth", 2}}},
    {"arcanite",
     L"Transmute: Arcanite",
     {12360, L"Arcanite Bar", 1},
     {{12363, L"Arcane Crystal", 1}, {12359, L"Thorium Bar", 1}}},
    {"legionite",
     L"Transmute: Legionite",
     {251290, L"Legionite Bar", 1},
     {{248819, L"Fel Crystal", 1}, {251291, L"Heavy Thorium Bar", 1}}},
    {"saltshaker", L"Salt Shaker", {15409, L"Refined Deeprock Salt", 1}, {{8150, L"Deeprock Salt", 1}}},
    {"air_to_fire", L"Transmute: Air to Fire", {7078, L"Essence of Fire", 1}, {{7082, L"Essence of Air", 1}}},
    {"fire_to_earth",
     L"Transmute: Fire to Earth",
     {7076, L"Essence of Earth", 1},
     {{7078, L"Essence of Fire", 1}}},
    {"earth_to_water",
     L"Transmute: Earth to Water",
     {7080, L"Essence of Water", 1},
     {{7076, L"Essence of Earth", 1}}},
    {"water_to_air",
     L"Transmute: Water to Air",
     {7082, L"Essence of Air", 1},
     {{7080, L"Essence of Water", 1}}},
    {"undeath_to_water",
     L"Transmute: Undeath to Water",
     {7080, L"Essence of Water", 1},
     {{12808, L"Essence of Undeath", 1}}},
    {"water_to_undeath",
     L"Transmute: Water to Undeath",
     {12808, L"Essence of Undeath", 1},
     {{7080, L"Essence of Water", 1}}},
    {"life_to_earth",
     L"Transmute: Life to Earth",
     {7076, L"Essence of Earth", 1},
     {{12803, L"Living Essence", 1}}},
    {"earth_to_life",
     L"Transmute: Earth to Life",
     {12803, L"Living Essence", 1},
     {{7076, L"Essence of Earth", 1}}},
    {"iron_to_gold", L"Transmute: Iron to Gold", {3577, L"Gold Bar", 1}, {{3575, L"Iron Bar", 1}}},
    {"mithril_to_truesilver",
     L"Transmute: Mithril to Truesilver",
     {6037, L"Truesilver Bar", 1},
     {{3860, L"Mithril Bar", 1}}},
    {"elemental_fire",
     L"Transmute: Elemental Fire",
     {7068, L"Elemental Fire", 3},
     {{7077, L"Heart of Fire", 1}}},
};
const Recipe *recipe(string_view key) {
    for (auto &r : recipes)
        if (r.key == key)
            return &r;
    return nullptr;
}

// SavedVariables is data only. Accept string-keyed tables and scalar fields, never execute Lua.
namespace {
struct Value {
    string scalar;
    map<string, Value, less<>> fields;
    bool table = false;
    const Value &operator[](string_view k) const {
        static const Value empty;
        auto it = fields.find(k);
        return it == fields.end() ? empty : it->second;
    }
    bool yes() const { return scalar == "true"; }
};
struct Parser {
    string_view s;
    [[noreturn]] static void fail() { throw runtime_error("Invalid SavedVariables"); }
    void skip() {
        for (;;) {
            s.remove_prefix(min(s.size(), s.find_first_not_of(" \t\n\r")));
            if (!s.starts_with("--"))
                return;
            s.remove_prefix(min(s.size(), s.find('\n')));
        }
    }
    bool take(char c) {
        skip();
        if (!s.starts_with(c))
            return false;
        s.remove_prefix(1);
        return true;
    }
    void expect(char c) {
        if (!take(c))
            fail();
    }
    string quoted() {
        expect('"');
        string v;
        while (!s.empty()) {
            char c = s.front();
            s.remove_prefix(1);
            if (c == '"')
                return v;
            if (c == '\\') {
                if (s.empty())
                    fail();
                c = s.front();
                s.remove_prefix(1);
            }
            v += c;
        }
        fail();
    }
    Value parse(int depth = 0) {
        if (depth > 12)
            fail();
        Value v;
        if (take('{')) {
            v.table = true;
            while (!take('}')) {
                expect('[');
                auto key = quoted();
                expect(']');
                expect('=');
                v.fields[key] = parse(depth + 1);
                if (!take(',')) {
                    expect('}');
                    break;
                }
            }
        } else if (s.starts_with('"'))
            v.scalar = quoted();
        else {
            size_t n = s.find_first_of(",} \n\t\r");
            if (!n || n == s.npos)
                fail();
            v.scalar = s.substr(0, n);
            s.remove_prefix(n);
        }
        return v;
    }
    Value root() {
        if (s.starts_with("\xef\xbb\xbf"))
            s.remove_prefix(3);
        skip();
        constexpr string_view name = "CraftCooldownAlertShared";
        if (!s.starts_with(name))
            fail();
        s.remove_prefix(name.size());
        expect('=');
        Value out = parse();
        skip();
        if (!s.empty() || !out["chars"].table)
            fail();
        return out;
    }
};
} // namespace
vector<Cooldown> parseSave(string_view text, const string &account) {
    auto root = Parser{text}.root();
    vector<Cooldown> list;
    for (auto &[guid, ch] : root["chars"].fields) {
        if (ch["tracking"].scalar == "false")
            continue;
        auto name = wide(ch["name"].scalar.empty() ? guid : ch["name"].scalar);
        for (auto &[key, state] : ch["cooldowns"].fields) {
            if (!state["known"].yes())
                continue;
            const auto &raw = state["readyAt"].scalar;
            if (raw.empty())
                continue;
            char *end = nullptr;
            double n = strtod(raw.c_str(), &end);
            if (end != raw.data() + raw.size() || !(n >= 0 && n < 253402300799.0))
                continue;
            auto r = recipe(key);
            list.push_back({account + "|" + guid + "|" + key, name, r ? r->name : wide(key), r,
                            Seconds(ceil(n)), state["suppressed"].yes() || state["alerted"].yes()});
        }
    }
    return list;
}
Save loadSave(const wstring &accounts) {
    Save save;
    WIN32_FIND_DATAW entry{};
    HANDLE search = FindFirstFileW((accounts + L"\\*").c_str(), &entry);
    if (search == INVALID_HANDLE_VALUE)
        return save;
    unique_ptr<void, decltype(&FindClose)> close(search, FindClose);
    do {
        if (!(entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) || entry.cFileName[0] == L'.')
            continue;
        auto account = accounts + L"\\" + entry.cFileName;
        auto path = account + L"\\SavedVariables\\CraftCooldownAlert.lua";
        WIN32_FILE_ATTRIBUTE_DATA attr{};
        if (!GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &attr))
            continue;
        auto stamp = attr.ftLastWriteTime;
        auto modified = Seconds(((uint64_t(stamp.dwHighDateTime) << 32) | stamp.dwLowDateTime) / 10000000) -
                        11644473600LL;
        save.modified = max(save.modified, modified);
        auto rows = parseSave(readFile(path, 4 << 20), utf8(account));
        for (auto &r : rows)
            save.rows.push_back(std::move(r));
    } while (FindNextFileW(search, &entry));
    sort(save.rows.begin(), save.rows.end(),
         [](auto &a, auto &b) { return a.ready == b.ready ? a.id < b.id : a.ready < b.ready; });
    return save;
}
History readHistory(const wstring &path) {
    History h;
    if (GetFileAttributesW(path.c_str()) == INVALID_FILE_ATTRIBUTES &&
        (GetLastError() == ERROR_FILE_NOT_FOUND || GetLastError() == ERROR_PATH_NOT_FOUND))
        return h;
    auto data = readFile(path, 8 << 20);
    string_view s = data;
    while (!s.empty()) {
        auto line = s.substr(0, s.find('\n'));
        s.remove_prefix(min(s.size(), line.size() + 1));
        if (line.ends_with('\r'))
            line.remove_suffix(1);
        auto i = line.find('\t');
        if (i == line.npos)
            continue;
        Seconds t = 0;
        auto r = from_chars(line.data(), line.data() + i, t);
        if (r.ec == errc() && r.ptr == line.data() + i && t > 0 && t < 253402300799LL)
            h[string(line.substr(i + 1))] = t;
    }
    return h;
}
void saveHistory(const wstring &path, const History &history) {
    CreateDirectoryW(parentOf(path).c_str(), nullptr);
    string s;
    for (auto &[key, t] : history)
        s += to_string(t) + "\t" + key + "\n";
    auto tmp = path + L".tmp-" + to_wstring(GetCurrentProcessId());
    writeNew(tmp, s);
    if (!MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        DeleteFileW(tmp.c_str());
        throw runtime_error("Cannot save alert history");
    }
}
bool due(const Cooldown &t, const History &h, Seconds now) {
    auto it = h.find(t.id);
    return !t.muted && t.ready > 0 && t.ready <= now && (it == h.end() || t.ready > it->second + 2);
}

string House::id() const {
    static constexpr const char *types[] = {"normal", "pvp", "rp", "rppvp"};
    static constexpr const char *groups[] = {"alliance", "horde", "blackwater"};
    return string("forever.") + types[rule] + "." + groups[faction] + (region ? ".eu" : ".us");
}
wstring House::label() const {
    return wstring(regions[region]) + L" / " + rules[rule] + L" / " + factions[faction];
}
House House::fromID(string_view id) {
    for (int a = 0; a < 2; ++a)
        for (int b = 0; b < 4; ++b)
            for (int c = 0; c < 3; ++c) {
                House h{a, b, c};
                if (h.id() == id)
                    return h;
            }
    return {};
}

Market readMarket(string_view data, const House &house) {
    Json doc(data);
    auto o = doc.root();
    auto items = field(o, "items");
    auto cut = yyjson_get_num(field(o, "cut"));
    auto stamp = yyjson_get_sint(field(o, "updated"));
    if (jsonText(field(o, "market")) != house.id() || stamp <= 0 || (cut != 0.05 && cut != 0.15) ||
        !yyjson_arr_size(items))
        throw runtime_error("Invalid market data");
    Market m{stamp, cut == 0.05 ? 5 : 15, {}};
    size_t i, n;
    yyjson_val *item;
    yyjson_arr_foreach(items, i, n, item) {
        auto price = yyjson_get_sint(field(item, "min"));
        auto id = yyjson_get_int(field(item, "id"));
        if (price <= 0 || price >= (1LL << 45) || yyjson_get_sint(field(item, "qty")) <= 0)
            continue;
        for (auto &r : recipes)
            if (r.output.id == id || r.inputs[0].id == id || r.inputs[1].id == id) {
                m.prices[id] = price;
                break;
            }
    }
    return m;
}
int64_t Market::unit(int id) const {
    auto it = prices.find(id);
    return it == prices.end() ? 0 : it->second;
}
Estimate Market::estimate(const Recipe *r) const {
    if (!r)
        return {};
    Estimate e;
    e.sale = unit(r->output.id) * r->output.qty;
    e.cut = e.sale * fee / 100;
    e.valid = e.sale > 0;
    for (auto &mat : r->inputs)
        if (mat.id) {
            auto price = unit(mat.id);
            if (!price)
                e.valid = false;
            e.cost += mat.qty * price;
        }
    return e;
}
Totals totals(const vector<Cooldown> &list, const Market &market, Seconds now) {
    Totals p;
    for (auto &t : list) {
        auto e = market.estimate(t.craft);
        if (!e.valid) {
            p.missing++;
            continue;
        }
        if (e.net() > 0) {
            p.all += e.net();
            if (t.ready <= now)
                p.ready += e.net();
        }
    }
    return p;
}
wstring coins(int64_t n) {
    if (n < 0)
        return L"-" + coins(-n);
    wchar_t b[64];
    if (n >= 10000)
        swprintf_s(b, L"%lldg %02llds %02lldc", n / 10000, n / 100 % 100, n % 100);
    else if (n >= 100)
        swprintf_s(b, L"%llds %02lldc", n / 100, n % 100);
    else
        swprintf_s(b, L"%lldc", n);
    return b;
}
int Scroll::top() const {
    int last = count - visibleRows;
    if (last <= 0)
        return trackY;
    return trackY + (first * (trackHeight - size()) + last / 2) / last;
}
int Scroll::rowAt(int y) const {
    if (count <= visibleRows)
        return 0;
    int span = trackHeight - size();
    return (clamp(y - trackY, 0, span) * (count - visibleRows) + span / 2) / span;
}
} // namespace cca
