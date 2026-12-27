#include "common.h"
#include <bcrypt.h>
#include <map>

int64_t ticks_per_second() {
    static const int64_t f = [] { LARGE_INTEGER v; QueryPerformanceFrequency(&v); return (int64_t)v.QuadPart; }();
    return f;
}
int64_t ticks() { LARGE_INTEGER v; QueryPerformanceCounter(&v); return v.QuadPart; }
int64_t now_ms() {
    static const int64_t start = ticks();
    return (ticks() - start) * 1000 / ticks_per_second();
}
int64_t utc_100ns() {
    FILETIME f; GetSystemTimeAsFileTime(&f);
    return ((int64_t)f.dwHighDateTime << 32) | f.dwLowDateTime;
}

namespace {
struct Start { void (*fn)(); };
DWORD WINAPI thread_main(LPVOID p) {
    Start s = *static_cast<Start*>(p);
    delete static_cast<Start*>(p);
    s.fn();
    return 0;
}
std::wstring g_game;
} // namespace

void start_thread(void (*fn)(), int priority) {
    HANDLE h = CreateThread(nullptr, 0, thread_main, new Start{fn}, 0, nullptr);
    if (!h) return;
    SetThreadPriority(h, priority);
    CloseHandle(h);
}

// ---------------------------------------------------------------- files
void set_module(HMODULE self) {
    // <game>\reframework\plugins\re4_coop_4p.dll
    std::wstring p(32768, L'\0');
    p.resize(GetModuleFileNameW(self, &p[0], (DWORD)p.size()));
    for (int i = 0; i < 3; i++) {
        size_t s = p.find_last_of(L"\\/");
        if (s == std::wstring::npos) break;
        p.resize(s);
    }
    g_game = p;
}
const std::wstring& game_dir() { return g_game; }
std::wstring data_file(const char* name) { return g_game + L"\\reframework\\data\\coop\\" + wide(name); }
void make_dirs(const std::wstring& path) {
    for (size_t s = path.find(L'\\', g_game.size() + 1);; s = path.find(L'\\', s + 1)) {
        CreateDirectoryW(path.substr(0, s).c_str(), nullptr);
        if (s == std::wstring::npos) break;
    }
}
bool file_exists(const std::wstring& path) {
    DWORD a = GetFileAttributesW(path.c_str());
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}
bool file_info(const std::wstring& path, int64_t* mtime, int64_t* size) {
    WIN32_FILE_ATTRIBUTE_DATA d;
    if (!GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &d)) return false;
    if (mtime) *mtime = ((int64_t)d.ftLastWriteTime.dwHighDateTime << 32) | d.ftLastWriteTime.dwLowDateTime;
    if (size) *size = ((int64_t)d.nFileSizeHigh << 32) | d.nFileSizeLow;
    return true;
}
bool read_file(const std::wstring& path, Bytes& out) {
    out.clear();
    HANDLE f = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (f == INVALID_HANDLE_VALUE) return false;
    LARGE_INTEGER n;
    bool ok = GetFileSizeEx(f, &n) && n.QuadPart <= (8 << 20);
    if (ok) {
        out.resize((size_t)n.QuadPart);
        size_t i = 0;
        while (i < out.size()) {
            DWORD r = 0;
            if (!ReadFile(f, &out[i], (DWORD)(out.size() - i), &r, nullptr) || r == 0) break;
            i += r;
        }
        out.resize(i);
    }
    CloseHandle(f);
    return ok;
}
static bool write_plain(const std::wstring& path, const Bytes& data, DWORD share) {
    HANDLE f = CreateFileW(path.c_str(), GENERIC_WRITE, share, nullptr, CREATE_ALWAYS, 0, nullptr);
    if (f == INVALID_HANDLE_VALUE) return false;
    DWORD w = 0;
    bool ok = data.empty() || (WriteFile(f, data.data(), (DWORD)data.size(), &w, nullptr) && w == data.size());
    CloseHandle(f);
    return ok;
}
bool write_whole(const std::wstring& path, const Bytes& data) {
    const std::wstring tmp = path + L".tmp";
    if (write_plain(tmp, data, 0))
        for (int i = 0; i < 30; i++) { // the swap fails while the game has the file open: try again
            if (MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING)) return true;
            if (i < 20) SwitchToThread(); else Sleep(1);
        }
    for (int i = 0; i < 5; i++) {
        if (write_plain(path, data, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE)) { DeleteFileW(tmp.c_str()); return true; }
        Sleep(2);
    }
    return false;
}

static Mutex g_later_lock;
static std::map<std::wstring, Bytes>& later_queue() { static auto* q = new std::map<std::wstring, Bytes>(); return *q; }
static HANDLE g_later_event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
static void later_loop() {
    for (;;) {
        WaitForSingleObject(g_later_event, 1000);
        for (;;) {
            std::wstring path; Bytes data;
            {
                Guard g(g_later_lock);
                auto& q = later_queue();
                if (q.empty()) break;
                path = q.begin()->first; data.swap(q.begin()->second); q.erase(q.begin());
            }
            write_whole(path, data);
        }
    }
}
void write_later(const std::wstring& path, Bytes data) {
    {
        Guard g(g_later_lock);
        static bool running = false;
        later_queue()[path] = std::move(data);
        if (!running) { running = true; start_thread(later_loop, THREAD_PRIORITY_BELOW_NORMAL); }
    }
    SetEvent(g_later_event);
}

void note(const std::string& line) {
    static Mutex m;
    Guard g(m);
    const std::wstring p = data_file("conexao_log.txt");
    int64_t size = 0;
    if (file_info(p, nullptr, &size) && size > 200000) DeleteFileW(p.c_str());
    SYSTEMTIME t; GetLocalTime(&t);
    char head[40];
    wsprintfA(head, "%02d/%02d %02d:%02d:%02d ", t.wDay, t.wMonth, t.wHour, t.wMinute, t.wSecond);
    const std::string s = head + line + "\r\n";
    HANDLE f = CreateFileW(p.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_ALWAYS, 0, nullptr);
    if (f == INVALID_HANDLE_VALUE) return;
    DWORD w; WriteFile(f, s.data(), (DWORD)s.size(), &w, nullptr);
    CloseHandle(f);
}

// ---------------------------------------------------------------- text
Bytes to_bytes(const std::string& s) { return Bytes(s.begin(), s.end()); }
std::string to_string(const Bytes& b) { return std::string(b.begin(), b.end()); }
std::string utf8(const std::wstring& w) {
    if (w.empty()) return "";
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), nullptr, 0, nullptr, nullptr);
    std::string s(n, '\0');
    WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), &s[0], n, nullptr, nullptr);
    return s;
}
std::wstring wide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring w(n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &w[0], n);
    return w;
}
std::string json_escape(const std::string& s) {
    std::string o;
    for (char c : s) {
        if (c == '"' || c == '\\') { o += '\\'; o += c; }
        else o += (unsigned char)c < 32 ? ' ' : c;
    }
    return o;
}
static size_t json_value(const std::string& j, const char* key) {
    const std::string k = std::string("\"") + key + "\"";
    size_t i = j.find(k);
    if (i == std::string::npos) return i;
    i += k.size();
    while (i < j.size() && (j[i] == ' ' || j[i] == '\t' || j[i] == '\r' || j[i] == '\n')) i++;
    if (i >= j.size() || j[i] != ':') return std::string::npos;
    i++;
    while (i < j.size() && (j[i] == ' ' || j[i] == '\t' || j[i] == '\r' || j[i] == '\n')) i++;
    return i < j.size() ? i : std::string::npos;
}
std::string json_text(const std::string& j, const char* key, bool (*ok)(char)) {
    size_t i = json_value(j, key);
    if (i == std::string::npos || j[i] != '"') return "";
    size_t e = ++i;
    while (e < j.size() && j[e] != '"') { if (!ok(j[e])) return ""; e++; }
    return e < j.size() ? j.substr(i, e - i) : "";
}
bool json_int(const std::string& j, const char* key, int* out) {
    size_t i = json_value(j, key);
    if (i == std::string::npos || j[i] < '0' || j[i] > '9') return false;
    long long v = 0;
    while (i < j.size() && j[i] >= '0' && j[i] <= '9' && v < 100000000) v = v * 10 + (j[i++] - '0');
    *out = (int)v;
    return true;
}
bool random_bytes(void* p, size_t n) { return BCryptGenRandom(nullptr, (PUCHAR)p, (ULONG)n, BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0; }
