#include "channel.h"

namespace channel {
namespace {
constexpr uint32_t kMagic = 0x32433452, kMagic4 = 0x35433452; // the second one is of the 4-player version
constexpr int64_t kBank = 131072, kBase = 65536, kFresh = 1500, kNever = -1000000;

Mutex g_out_lock, g_in_lock;
HANDLE g_out = INVALID_HANDLE_VALUE, g_in = INVALID_HANDLE_VALUE;
uint32_t g_beat, g_status_n, g_ping_n, g_n;
uint32_t g_game_head, g_game_echo, g_game_packet, g_game_alive, g_game_log;
bool g_have_echo;
int64_t g_echo_at = kNever, g_packet_at = kNever, g_alive_at = kNever, g_packet_utc;
std::string g_alive;

void put32(uint8_t* b, uint32_t v) { memcpy(b, &v, 4); }
uint32_t get32(const uint8_t* b) { uint32_t v; memcpy(&v, b, 4); return v; }

HANDLE open_file(const std::wstring& path, int64_t size) {
    // "temporary": Windows keeps it in memory and hardly writes to the disk
    HANDLE f = CreateFileW(path.c_str(), GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                           OPEN_ALWAYS, FILE_ATTRIBUTE_TEMPORARY, nullptr);
    if (f == INVALID_HANDLE_VALUE) return f;
    LARGE_INTEGER n;
    if (GetFileSizeEx(f, &n) && n.QuadPart < size) {
        n.QuadPart = size;
        SetFilePointerEx(f, n, nullptr, FILE_BEGIN);
        SetEndOfFile(f);
    }
    return f;
}
bool read_at(HANDLE f, int64_t pos, uint8_t* b, uint32_t n) {
    uint32_t i = 0;
    while (i < n) {
        OVERLAPPED o{}; o.Offset = (DWORD)(pos + i); o.OffsetHigh = (DWORD)((pos + i) >> 32);
        DWORD r = 0;
        if (!ReadFile(f, b + i, n - i, &r, &o) || r == 0) return false;
        i += r;
    }
    return true;
}
bool write_at(HANDLE f, int64_t pos, const uint8_t* b, uint32_t n) {
    OVERLAPPED o{}; o.Offset = (DWORD)pos; o.OffsetHigh = (DWORD)(pos >> 32);
    DWORD w = 0;
    return WriteFile(f, b, n, &w, &o) && w == n;
}

void head_locked() {
    g_beat++;
    uint8_t h[28];
    put32(h, kMagic); put32(h + 4, g_beat); put32(h + 8, g_game_head);
    put32(h + 12, g_n); put32(h + 16, g_status_n); put32(h + 20, g_ping_n); put32(h + 24, g_beat);
    write_at(g_out, 0, h, sizeof h);
}
bool block(int64_t pos, uint32_t number, const uint8_t* p, size_t n, bool fits) {
    if (!fits) n = 0;
    Bytes b(n + 12);
    put32(&b[0], number); put32(&b[4], fits ? (uint32_t)n : 0xFFFFFFFFu);
    if (n) memcpy(&b[8], p, n);
    put32(&b[8 + n], number);
    return write_at(g_out, pos, b.data(), (uint32_t)b.size());
}

bool game_head(uint32_t r[7]) {
    uint8_t h[28];
    if (!read_at(g_in, 0, h, sizeof h)) return false;
    for (int i = 0; i < 7; i++) r[i] = get32(h + i * 4);
    return r[0] == kMagic && r[1] == r[6];
}
bool game_block(int64_t pos, uint32_t number, uint32_t max, Bytes& out) {
    uint8_t a[8];
    if (!read_at(g_in, pos, a, 8) || get32(a) != number) return false;
    const uint32_t n = get32(a + 4);
    if (n > max - 12) return false;
    out.resize(n + 4);
    if (!read_at(g_in, pos + 8, out.data(), n + 4) || get32(&out[n]) != number) return false;
    out.resize(n);
    return true;
}
// "name.json\ncontent": the logs the scripts ask to have written. Only letters, digits and _, only .json, only in this folder.
void write_log(const Bytes& b) {
    size_t i = 0;
    while (i < b.size() && b[i] != '\n') i++;
    if (i == b.size() || i < 6 || i > 80) return;
    const std::string name(b.begin(), b.begin() + i);
    if (name.compare(i - 5, 5, ".json") != 0) return;
    for (size_t k = 0; k < i - 5; k++) {
        const char c = name[k];
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_')) return;
    }
    write_later(data_file(name.c_str()), Bytes(b.begin() + i + 1, b.end()));
}
// on the title screen the game only sends the seed of the next new game ("so":1). It goes to the others, but nobody is playing yet
bool seed_only(const Bytes& p) {
    return p.size() <= 2000 && to_string(p).find("\"so\":1") != std::string::npos;
}
} // namespace

static bool beating(const char* file, uint32_t magic) {
    HANDLE f = CreateFileW(data_file(file).c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (f == INVALID_HANDLE_VALUE) return false;
    uint8_t a[8] = {}, b[8] = {};
    bool ok = read_at(f, 0, a, 8);
    Sleep(400); // it changes this number every 100 ms
    ok = ok && read_at(f, 0, b, 8);
    CloseHandle(f);
    return ok && get32(a) == magic && get32(a + 4) != get32(b + 4);
}
bool other_program_active() { return beating("canal2_exe.bin", kMagic) || beating("canal_exe.bin", kMagic4); }
void open() {
    Guard a(g_out_lock); Guard b(g_in_lock);
    g_out = open_file(data_file("canal2_exe.bin"), kBase + 4 * kBank);
    g_in = open_file(data_file("canal2_jogo.bin"), kBase + 12 * kBank);
    if (g_out == INVALID_HANDLE_VALUE || g_in == INVALID_HANDLE_VALUE) {
        if (g_out != INVALID_HANDLE_VALUE) CloseHandle(g_out);
        if (g_in != INVALID_HANDLE_VALUE) CloseHandle(g_in);
        g_out = g_in = INVALID_HANDLE_VALUE;
        return;
    }
    g_beat = (uint32_t)GetTickCount64();
    g_status_n = g_ping_n = g_beat;
    uint32_t h[7]; // what is already there belongs to another time
    if (game_head(h)) { g_game_head = h[1]; g_game_echo = h[2]; g_game_packet = h[3]; g_game_alive = h[4]; g_game_log = h[5]; }
    head_locked();
}
void beat() { Guard g(g_out_lock); if (g_out != INVALID_HANDLE_VALUE) head_locked(); }
bool partner(uint32_t number, const Bytes& p) {
    Guard g(g_out_lock);
    if (g_out == INVALID_HANDLE_VALUE) return false;
    const bool fits = (int64_t)p.size() <= kBank - 12;
    if (!block(kBase + (number % 4) * kBank, number, p.data(), p.size(), fits)) return false;
    g_n = number;
    return fits;
}
void status(const std::string& s) {
    Guard g(g_out_lock);
    if (g_out == INVALID_HANDLE_VALUE || s.size() > 8000) return;
    if (block(4096 + ((g_status_n + 1) % 2) * 8192, g_status_n + 1, (const uint8_t*)s.data(), s.size(), true)) { g_status_n++; head_locked(); }
}
void ping(const std::string& s) {
    Guard g(g_out_lock);
    if (g_out == INVALID_HANDLE_VALUE || s.size() > 1000) return;
    if (block(24576 + ((g_ping_n + 1) % 2) * 1024, g_ping_n + 1, (const uint8_t*)s.data(), s.size(), true)) { g_ping_n++; head_locked(); }
}
bool read(Bytes& out) {
    Guard g(g_in_lock);
    if (g_in == INVALID_HANDLE_VALUE) return false;
    uint32_t h[7];
    if (!game_head(h) || h[1] == g_game_head) return false;
    g_game_head = h[1];
    if (h[2] != g_game_echo) { g_game_echo = h[2]; if (g_have_echo) g_echo_at = now_ms(); g_have_echo = true; }
    Bytes b;
    if (h[4] != g_game_alive) {
        if (game_block(1024 + (h[4] % 2) * 1024, h[4], 1024, b)) { g_alive = to_string(b); g_alive_at = now_ms(); }
        g_game_alive = h[4];
    }
    if (h[5] != g_game_log) {
        uint32_t d = h[5] - g_game_log;
        if (d > 8) d = 1;
        for (uint32_t x = h[5] - d + 1; d > 0; x++, d--)
            if (game_block(kBase + (4 + x % 8) * kBank, x, (uint32_t)kBank, b)) write_log(b);
        g_game_log = h[5];
    }
    if (h[3] != g_game_packet) {
        const bool ok = game_block(kBase + (h[3] % 4) * kBank, h[3], (uint32_t)kBank, b);
        g_game_packet = h[3];
        if (ok && b.size() > 12 && b.front() == '{' && b.back() == '}') {
            if (!seed_only(b)) g_packet_at = now_ms();
            g_packet_utc = utc_100ns();
            out.swap(b);
            return true;
        }
    }
    return false;
}
bool game_reads() { Guard g(g_in_lock); return g_in != INVALID_HANDLE_VALUE && now_ms() - g_echo_at < kFresh; }
int64_t packet_age() { Guard g(g_in_lock); return now_ms() - g_packet_at; }
int64_t packet_utc() { Guard g(g_in_lock); return g_packet_utc; }
bool alive(std::string& j) { Guard g(g_in_lock); j = g_alive; return now_ms() - g_alive_at < 8000; }
} // namespace channel
