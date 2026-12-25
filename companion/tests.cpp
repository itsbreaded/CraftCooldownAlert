#include "update.h"
#include <cassert>
#include <cstdio>
#include <set>

using namespace cca;
using namespace std;
static void cooldownTests() {
    constexpr auto fixture = R"(CraftCooldownAlertShared = {
 ["chars"] = {
  ["a"] = { ["name"]="First Last", ["cooldowns"]={
    ["arcanite"]={["known"]=true,["readyAt"]=100.5,},
    ["mooncloth"]={["known"]=true,["readyAt"]=0,},
    ["iron_to_gold"]={["known"]=true,["readyAt"]=10,["suppressed"]=true,},
    ["air_to_fire"]={["known"]=true,["readyAt"]=10,["alerted"]=true,},
    ["elemental_fire"]={["known"]=false,["readyAt"]=10,},
    ["saltshaker"]={["known"]=true,},
  },},
  ["b"] = {["tracking"]=false,["cooldowns"]={
    ["mooncloth"]={["known"]=true,["readyAt"]=90,},},},
 },
})";
    auto rows = parseSave(fixture, "account");
    assert(rows.size() == 4);
    for (auto &row : rows) {
        if (row.id == "account|a|arcanite") {
            assert(row.character == L"First Last" && row.name == L"Transmute: Arcanite" && row.ready == 101);
            assert(!due(row, {}, 100) && due(row, {}, 101));
            History history{{row.id, 101}};
            saveHistory(L".\\notifications.txt", history);
            auto saved = readHistory(L".\\notifications.txt");
            assert(saved == history);
            row.ready = 103;
            assert(!due(row, saved, 200));
            row.ready = 301;
            assert(due(row, saved, 301));
        } else
            assert(!due(row, {}, 200));
    }
    string changed = fixture;
    changed.replace(changed.find("100.5"), 5, R"(0,["suppressed"]=true)");
    auto saved = parseSave(changed, "account");
    assert(saved.size() == 4);
    for (auto &r : saved)
        assert(!due(r, {}, 200));
    try {
        parseSave(changed.substr(0, changed.rfind('}')), "account");
        assert(false);
    } catch (const runtime_error &) {
    }
}
static void marketTests() {
    constexpr auto prices =
        R"({"market":"forever.normal.alliance.us","updated":1700000000,"cut":0.05,"items":[
 {"id":12360,"min":252500,"qty":4},{"id":12363,"min":159499,"qty":1},{"id":12359,"min":2500,"qty":2},
 {"id":14342,"min":10000,"qty":1},{"id":14256,"min":5000,"qty":2},
 {"id":7068,"min":500,"qty":3},{"id":7077,"min":1000,"qty":1},
 {"id":15409,"min":500,"qty":1},{"id":8150,"min":100,"qty":0}]})";
    set<string> ids;
    for (int a = 0; a < 2; a++)
        for (int b = 0; b < 4; b++)
            for (int c = 0; c < 3; c++) {
                House h{a, b, c};
                ids.insert(h.id());
                assert(House::fromID(h.id()) == h);
            }
    assert(ids.size() == 24);
    try {
        readMarket(prices, {1, 0, 0});
        assert(false);
    } catch (const runtime_error &) {
    }
    auto m = readMarket(prices, {});
    auto e = m.estimate(recipe("arcanite"));
    assert(e.valid && e.sale == 252500 && e.cost == 161999 && e.cut == 12625 && e.net() == 77876);
    assert(m.estimate(recipe("mooncloth")).net() == -500);
    assert(m.estimate(recipe("elemental_fire")).net() == 425);
    assert(!m.estimate(recipe("saltshaker")).valid && !m.estimate(nullptr).valid);
    auto t = totals({{"", L"", L"", recipe("arcanite"), 99, true},
                     {"", L"", L"", recipe("mooncloth"), 0, false},
                     {"", L"", L"", recipe("elemental_fire"), 101, false},
                     {"", L"", L"", recipe("saltshaker"), 0, false}},
                    m, 100);
    assert(t.ready == 77876 && t.all == 78301 && t.missing == 1);
    m.fee = 15;
    m.prices[8150] = 100;
    assert(m.estimate(recipe("saltshaker")).net() == 325);
    assert(coins(-77876) == L"-7g 78s 76c" && coins(0) == L"0c");
}
static void updateTests() {
    bool more;
    auto c = newest(R"([{"tag_name":"v9.0.0"},{"tag_name":"companion-v3.0.0","draft":true},
 {"tag_name":"companion-v4.0.0","prerelease":true},{"tag_name":"companion-v02.1.1"},
 {"tag_name":"companion-v2.0.10","assets":[{"name":"CraftCooldownAlert.exe","digest":"abc"}]},
 {"tag_name":"companion-v2.0.11-beta"},{"tag_name":"companion-v2.0.9"}])",
                    "2.0.1", more);
    assert(c.version == "2.0.10" && c.digest == "abc" && !more);
    assert(newest(R"([{"tag_name":"companion-v1.1.0"}])", APP_VERSION, more).version.empty());
    assert(!verify(APP_VERSION, "abc", string(64, 0)));
    assert(arguments(L"C:\\Some Folder\\", true) == L" --tray \"C:\\Some Folder\\\\\"");
    writeNew(L"failed.exe", "original");
    try {
        install(L"failed.exe", "invalid executable", L"");
        assert(false);
    } catch (const runtime_error &) {
    }
    assert(readFile(L"failed.exe", 100) == "original");
}
int wmain(int argc, wchar_t **argv) {
    if (argc == 4 && wstring_view(argv[1]) == L"verify") {
        auto data = readFile(argv[2], 32 << 20), sig = readFile(argv[3], 64);
        assert(verify("1.1.0", data, sig));
        assert(!verify("1.1.1", data, sig) && !verify("1.1.0", data, sig, "sha256:wrong"));
        data.back() ^= 1;
        assert(!verify("1.1.0", data, sig));
        return 0;
    }
    if (argc == 4 && wstring_view(argv[1]) == L"handoff") {
        install(executable(), readFile(argv[2], 32 << 20), arguments(argv[3], true));
        return 0;
    }
    cooldownTests();
    marketTests();
    updateTests();
    for (int n = 7; n < 100; n++)
        for (int i = 0; i <= n - visibleRows; i++) {
            Scroll s{n, i};
            assert(s.rowAt(s.top()) == i);
        }
    puts("Cooldown, market, scrollbar, update selection and rollback tests passed.");
}
