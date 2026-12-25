#include "update.h"
#include "json.h"
#include <bcrypt.h>
#include <charconv>
#include <monocypher-ed25519.h>
#include <tlhelp32.h>
#include <winhttp.h>
using namespace std;
namespace cca {
using Handle = unique_ptr<void, decltype(&CloseHandle)>;
using Internet = unique_ptr<void, decltype(&WinHttpCloseHandle)>;

static string get(wstring host, wstring path, size_t limit) {
    const auto agent = L"CraftCooldownAlert/" + wide(APP_VERSION);
    Internet session(WinHttpOpen(agent.c_str(), WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, nullptr, nullptr, 0),
                     WinHttpCloseHandle);
    if (!session)
        throw runtime_error("Cannot initialize HTTP");
    WinHttpSetTimeouts(session.get(), 10000, 10000, 15000, 15000);
    auto deadline = GetTickCount64() + 60000;
    for (int i = 0; i < 6; i++) {
        Internet server(WinHttpConnect(session.get(), host.c_str(), 443, 0), WinHttpCloseHandle);
        Internet req(WinHttpOpenRequest(server.get(), L"GET", path.c_str(), nullptr, nullptr, nullptr,
                                        WINHTTP_FLAG_SECURE),
                     WinHttpCloseHandle);
        DWORD policy = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
        if (!req || !WinHttpSetOption(req.get(), WINHTTP_OPTION_REDIRECT_POLICY, &policy, sizeof(policy)) ||
            !WinHttpSendRequest(req.get(), nullptr, 0, nullptr, 0, 0, 0) ||
            !WinHttpReceiveResponse(req.get(), nullptr))
            throw runtime_error("HTTPS request failed");
        DWORD status = 0, len = sizeof(status);
        WinHttpQueryHeaders(req.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr,
                            &status, &len, nullptr);
        if (status >= 300 && status < 400 && host != L"forever-gold.de") {
            wchar_t url[8192];
            len = sizeof(url);
            URL_COMPONENTS c{sizeof(c)};
            c.dwHostNameLength = c.dwUrlPathLength = c.dwExtraInfoLength = DWORD(-1);
            if (!WinHttpQueryHeaders(req.get(), WINHTTP_QUERY_LOCATION, nullptr, url, &len, nullptr) ||
                !WinHttpCrackUrl(url, 0, 0, &c) || c.nScheme != INTERNET_SCHEME_HTTPS || c.nPort != 443)
                break;
            host.assign(c.lpszHostName, c.dwHostNameLength);
            if (host != L"github.com" && !host.ends_with(L".githubusercontent.com"))
                break;
            path.assign(c.lpszUrlPath, c.dwUrlPathLength);
            if (c.dwExtraInfoLength)
                path.append(c.lpszExtraInfo, c.dwExtraInfoLength);
            continue;
        }
        if (status != 200)
            throw runtime_error("HTTP status " + to_string(status));
        string data;
        char buf[16384];
        DWORD count;
        do {
            if (GetTickCount64() > deadline || !WinHttpReadData(req.get(), buf, sizeof(buf), &count) ||
                data.size() + count > limit)
                throw runtime_error("Download failed or exceeded limit");
            data.append(buf, count);
        } while (count);
        return data;
    }
    throw runtime_error("Unexpected redirect");
}
Market fetchMarket(House house) {
    return readMarket(get(L"forever-gold.de", L"/api/v1/prices/" + wide(house.id()), 8 << 20), house);
}
static int64_t number(string_view v) {
    int64_t n = 0;
    for (int i = 0; i < 3; ++i) {
        auto p = v.find('.');
        if ((p == v.npos) != (i == 2))
            return -1;
        auto part = v.substr(0, p);
        unsigned k;
        auto r = from_chars(part.data(), part.data() + part.size(), k);
        if (r.ec != errc() || k >= 1 << 21 || part != to_string(k))
            return -1;
        n = (n << 21) | k;
        if (i != 2)
            v.remove_prefix(p + 1);
    }
    return n;
}
Candidate newest(string_view data, string_view current, bool &more) {
    Json doc(data);
    auto list = doc.root();
    if (!yyjson_is_arr(list))
        throw runtime_error("Invalid releases");
    more = yyjson_arr_size(list) >= 100;
    auto best = number(current);
    if (best < 0)
        throw runtime_error("Invalid version");
    Candidate result;
    size_t i, n;
    yyjson_val *row;
    yyjson_arr_foreach(list, i, n, row) {
        auto tag = jsonText(field(row, "tag_name"));
        if (!tag.starts_with("companion-v") || yyjson_is_true(field(row, "draft")) ||
            yyjson_is_true(field(row, "prerelease")))
            continue;
        tag.remove_prefix(11);
        if (tag == current)
            more = false;
        auto v = number(tag);
        if (v <= best)
            continue;
        best = v;
        result = {string(tag), {}};
        size_t j, m;
        yyjson_val *asset;
        yyjson_arr_foreach(field(row, "assets"), j, m,
                           asset) if (jsonText(field(asset, "name")) == "CraftCooldownAlert.exe")
            result.digest = jsonText(field(asset, "digest"));
    }
    return result;
}
bool verify(string_view version, string_view bytes, string_view sig, string_view digest) {
    static constexpr uint8_t key[] = {245, 208, 115, 185, 18,  212, 198, 1,   188, 94,  97,
                                      39,  103, 212, 8,   247, 109, 254, 137, 228, 239, 208,
                                      58,  212, 102, 131, 10,  161, 165, 171, 248, 32};
    uint8_t hash[32];
    if (sig.size() != 64 || bytes.empty() || bytes.size() > 32 << 20 ||
        BCryptHash(BCRYPT_SHA256_ALG_HANDLE, nullptr, 0, (PUCHAR)bytes.data(), ULONG(bytes.size()), hash,
                   32) != 0)
        return false;
    string hex;
    for (auto b : hash) {
        const char *digits = "0123456789abcdef";
        hex += digits[b >> 4];
        hex += digits[b & 15];
    }
    if (!digest.empty() && digest != "sha256:" + hex)
        return false;
    auto message = "CraftCooldownAlert windows-amd64 " + string(version) + "\n" + hex;
    return crypto_ed25519_check((const uint8_t *)sig.data(), key, (const uint8_t *)message.data(),
                                message.size()) == 0;
}
string checkUpdate() {
    for (int page = 1; page <= 10; ++page) {
        bool more;
        auto c =
            newest(get(L"api.github.com",
                       L"/repos/itsbreaded/CraftCooldownAlert/releases?per_page=100&page=" + to_wstring(page),
                       8 << 20),
                   APP_VERSION, more);
        if (!c.version.empty()) {
            auto path = L"/itsbreaded/CraftCooldownAlert/releases/download/companion-v" + wide(c.version) +
                        L"/CraftCooldownAlert.exe";
            auto sig = get(L"github.com", path + L".sig", 64);
            auto data = get(L"github.com", path, 32 << 20);
            if (c.digest.empty() || !verify(c.version, data, sig, c.digest))
                throw runtime_error("Release verification failed");
            return data;
        }
        if (!more)
            return {};
    }
    throw runtime_error("No recent companion release");
}
// These names and --handoff are also used by the Go 1.x updater.
static wstring eventName(DWORD id) { return L"Local\\CraftCooldownAlert.Ready." + to_wstring(id); }
static wstring backupName(const wstring &exe, DWORD id) { return exe + L".previous-" + to_wstring(id); }
wstring arguments(const wstring &root, bool hidden) {
    wstring args = hidden ? L" --tray" : L"";
    if (!root.empty()) {
        if (root.find(L'"') != root.npos)
            throw runtime_error("Invalid folder");
        args += L" \"" + root;
        for (auto i = root.rbegin(); i != root.rend() && *i == L'\\'; ++i)
            args += L'\\';
        args += L'"';
    }
    return args;
}
static bool restart(const wstring &exe, const wstring &args) {
    auto cmd = L"\"" + exe + L"\" --handoff" + args;
    Handle ready(CreateEventW(nullptr, TRUE, FALSE, eventName(GetCurrentProcessId()).c_str()), CloseHandle);
    if (!ready || GetLastError() == ERROR_ALREADY_EXISTS)
        return false;
    STARTUPINFOW si{};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi{};
    if (!CreateProcessW(exe.c_str(), cmd.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi))
        return false;
    CloseHandle(pi.hThread);
    Handle child(pi.hProcess, CloseHandle);
    HANDLE waits[] = {child.get(), ready.get()};
    if (WaitForMultipleObjects(2, waits, FALSE, 10000) == WAIT_OBJECT_0 + 1)
        return true;
    TerminateProcess(child.get(), 1);
    WaitForSingleObject(child.get(), 5000);
    return false;
}
void install(const wstring &exe, string_view bytes, const wstring &args) {
    auto old = backupName(exe, GetCurrentProcessId()), stage = old + L".tmp";
    writeNew(stage, bytes);
    if (!MoveFileW(exe.c_str(), old.c_str())) {
        DeleteFileW(stage.c_str());
        throw runtime_error("Cannot rename installed executable");
    }
    bool moved = MoveFileW(stage.c_str(), exe.c_str()) != 0;
    if (moved && restart(exe, args))
        return;
    if (!moved)
        DeleteFileW(stage.c_str());
    if (!MoveFileExW(old.c_str(), exe.c_str(), moved ? MOVEFILE_REPLACE_EXISTING : 0))
        throw runtime_error("Restore the .previous file in the application folder");
    throw runtime_error("Replacement failed to start. Restored previous version.");
}
bool acknowledge() {
    Handle snapshot(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0), CloseHandle);
    PROCESSENTRY32W p{};
    p.dwSize = sizeof(p);
    if (!Process32FirstW(snapshot.get(), &p))
        return false;
    while (p.th32ProcessID != GetCurrentProcessId())
        if (!Process32NextW(snapshot.get(), &p))
            return false;
    DWORD id = p.th32ParentProcessID;
    Handle ready(OpenEventW(EVENT_MODIFY_STATE, FALSE, eventName(id).c_str()), CloseHandle);
    Handle parent(OpenProcess(SYNCHRONIZE, FALSE, id), CloseHandle);
    auto old = backupName(executable(), id);
    if (!ready || !parent || !SetEvent(ready.get()))
        return false;
    if (WaitForSingleObject(parent.get(), 10000) == WAIT_OBJECT_0)
        DeleteFileW(old.c_str());
    return true;
}
} // namespace cca
