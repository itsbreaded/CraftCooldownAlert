#pragma once
#include "version.h"
#include <algorithm>
#include <cstdint>
#include <ctime>
#include <map>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>
#include <windows.h>

namespace cca {
using std::string;
using std::string_view;
using std::to_wstring;
using std::vector;
using std::wstring;
using Seconds = int64_t;

string utf8(const wstring &text);
wstring wide(string_view text);
wstring executable();
wstring parentOf(const wstring &path);
string readFile(const wstring &path, size_t limit);
void writeNew(const wstring &path, string_view data);

struct Material {
    int id;
    const wchar_t *name;
    int qty = 1;
};
struct Recipe {
    const char *key;
    const wchar_t *name;
    Material output;
    Material inputs[2];
};
const Recipe *recipe(string_view key);

struct Cooldown {
    string id;
    wstring character, name;
    const Recipe *craft;
    Seconds ready;
    bool muted;
};
struct Save {
    vector<Cooldown> rows;
    Seconds modified = 0;
};
vector<Cooldown> parseSave(string_view text, const string &account);
Save loadSave(const wstring &accounts);
using History = std::map<string, Seconds>;
History readHistory(const wstring &path);
void saveHistory(const wstring &path, const History &history);
bool due(const Cooldown &row, const History &history, Seconds now);

struct House {
    int region = 0, rule = 0, faction = 0;
    string id() const;
    wstring label() const;
    static House fromID(string_view id);
    bool operator==(const House &) const = default;
};
inline constexpr const wchar_t *regions[] = {L"US", L"EU"};
inline constexpr const wchar_t *rules[] = {L"Normal", L"PvP", L"RP", L"RP-PvP"};
inline constexpr const wchar_t *factions[] = {L"Alliance", L"Horde", L"Blackwater"};
struct Estimate {
    int64_t sale = 0, cost = 0, cut = 0;
    bool valid = false;
    int64_t net() const { return valid ? sale - cost - cut : 0; }
};
struct Market {
    Seconds updated = 0;
    int fee = 0;
    std::map<int, int64_t> prices;
    int64_t unit(int id) const;
    Estimate estimate(const Recipe *craft) const;
};
struct Totals {
    int64_t ready = 0, all = 0;
    int missing = 0;
};
Totals totals(const vector<Cooldown> &list, const Market &market, Seconds now);
Market readMarket(string_view data, const House &house);
wstring coins(int64_t n);

constexpr int visibleRows = 7, rowHeight = 58, tableY = 216, rowsY = tableY + 42, trackY = rowsY + 5,
              trackHeight = visibleRows * rowHeight - 10;
struct Scroll {
    int count, first;
    int size() const {
        return count <= visibleRows ? trackHeight : std::max(28, trackHeight * visibleRows / count);
    }
    int top() const;
    int rowAt(int y) const;
};
} // namespace cca
