#include "net.h"
#include "channel.h"
#include "steam.h"
#include "../third_party/miniz/miniz.h"
#include <algorithm>
#include <cmath>
#include <list>

namespace net {
namespace {
constexpr int64_t kAliveMs = 5000;       // nothing from someone for this long = left
constexpr int64_t kKeepSeatMs = 60000;   // seat kept for whoever dropped
constexpr int64_t kNever = -1000000;
constexpr int kPiece = 1000;

struct Player {
    int slot = 0;
    Endpoint ep;                         // where they are (as the host sees it)
    uint8_t cid[8] = {};                 // who they are (kept on their PC)
    bool on = false;
    int64_t seen = kNever;               // last time anything came from them, direct or passed on
    int64_t data = kNever;               // last game packet
    uint32_t seq = 0; bool has_seq = false;
    double ping = -1, avg = -1;
    int host_ping = -1;                  // their ping to the host (the host tells)
    int hist = 0;                        // last 8 direct pings: bit 1 = came back
    bool direct = false;
    Bytes pending; bool has_pending = false; // newest packet not yet handed to the scripts
    uint32_t written = 0;
    int signals = 0, receives = 0;       // how their game is doing, and whose data they get (bit = player number)
    int64_t signal_at = kNever;
    bool pieces = false;                 // only small pieces reach them
    int64_t since[kMaxPlayers + 1] = {}, last[kMaxPlayers + 1] = {}; // since when I send them each player's data
};

Mutex g_lock;
SOCKET g_udp = INVALID_SOCKET;
HANDLE g_arrived = CreateEventW(nullptr, FALSE, FALSE, nullptr);
Player g_p[kMaxPlayers + 1];
bool g_hosting = false;
int g_me = 0, g_refused = 0, g_their_version = 0;
Endpoint g_host;                         // guest: where the host is
uint8_t g_challenge[8], g_ticket[8], g_cid[8], g_key[16];
uint8_t g_before = 0;                    // guest: the number I had, to ask for it again when the host comes back
uint32_t g_seq = 0;
int g_signals = 0;
int64_t g_2p_at = kNever, g_started_at = 0, g_list_at = kNever, g_hello_at = kNever;
bool g_had_company = false;
int g_turn = 0;
uint16_t g_piece_id = 0;

struct Pieces { Endpoint from; int id = 0, missing = 0; std::vector<Bytes> parts; };
std::list<Pieces> g_pieces;

void put32(uint8_t* b, uint32_t v) { memcpy(b, &v, 4); }
void put16(uint8_t* b, uint16_t v) { memcpy(b, &v, 2); }
uint32_t get32(const uint8_t* b) { uint32_t v; memcpy(&v, b, 4); return v; }
uint16_t get16(const uint8_t* b) { uint16_t v; memcpy(&v, b, 2); return v; }

Bytes message(char type, size_t n) {
    Bytes b(n);
    b[0] = 'R'; b[1] = '4'; b[2] = 'Q'; b[3] = (uint8_t)type;
    memcpy(&b[4], g_ticket, 8);
    return b;
}
void send(const Bytes& b, const Endpoint& to) {
    if (!to.set()) return;
    if (is_steam(to)) { steam::send(to.port, b.data(), b.size()); return; }
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons(to.port); a.sin_addr.s_addr = to.ip;
    sendto(g_udp, (const char*)b.data(), (int)b.size(), 0, (sockaddr*)&a, sizeof a);
}
bool zeros(const uint8_t* a) { for (int i = 0; i < 8; i++) if (a[i]) return false; return true; }
bool same8(const uint8_t* a, const uint8_t* b) { return memcmp(a, b, 8) == 0; }
bool alive(const Player& p) { return p.on && now_ms() - p.seen < kAliveMs; }

// SipHash-2-4 of the address with a key drawn at each start: the number a guest has to send back
void address_number(const Endpoint& e, uint8_t out[8]) {
    uint64_t k0, k1; memcpy(&k0, g_key, 8); memcpy(&k1, g_key + 8, 8);
    uint64_t v0 = k0 ^ 0x736f6d6570736575ULL, v1 = k1 ^ 0x646f72616e646f6dULL, v2 = k0 ^ 0x6c7967656e657261ULL, v3 = k1 ^ 0x7465646279746573ULL;
    auto rot = [](uint64_t x, int b) { return (x << b) | (x >> (64 - b)); };
    auto round = [&] {
        v0 += v1; v1 = rot(v1, 13); v1 ^= v0; v0 = rot(v0, 32); v2 += v3; v3 = rot(v3, 16); v3 ^= v2;
        v0 += v3; v3 = rot(v3, 21); v3 ^= v0; v2 += v1; v1 = rot(v1, 17); v1 ^= v2; v2 = rot(v2, 32);
    };
    const uint64_t m = (uint64_t)e.ip | ((uint64_t)e.port << 32) | (6ULL << 56);
    v3 ^= m; round(); round(); v0 ^= m; v2 ^= 0xff; round(); round(); round(); round();
    const uint64_t h = v0 ^ v1 ^ v2 ^ v3;
    memcpy(out, &h, 8);
}

Bytes deflate(const Bytes& c) {
    Bytes o(c.size() + c.size() / 8 + 256);
    const size_t n = tdefl_compress_mem_to_mem(o.data(), o.size(), c.data(), c.size(), (int)tdefl_create_comp_flags_from_zip_params(6, -15, MZ_DEFAULT_STRATEGY));
    o.resize(n);
    return o;
}
bool inflate(const uint8_t* p, size_t n, Bytes& out) {
    out.resize(300001);
    const size_t r = tinfl_decompress_mem_to_mem(out.data(), out.size(), p, n, 0);
    if (r == TINFL_DECOMPRESS_MEM_TO_MEM_FAILED || r < 3 || r > 300000 || out[0] != '{' || out[r - 1] != '}') return false;
    out.resize(r);
    return true;
}

void reset() {
    for (int i = 1; i <= kMaxPlayers; i++) { const uint32_t w = g_p[i].written; g_p[i] = Player(); g_p[i].slot = i; g_p[i].written = w; }
    g_me = 0; g_refused = 0; g_their_version = 0; g_host = Endpoint(); g_list_at = g_hello_at = kNever;
    memset(g_challenge, 0, 8); memset(g_ticket, 0, 8);
    g_started_at = now_ms(); g_had_company = false; g_2p_at = kNever; g_pieces.clear();
}
void say_goodbye() {
    if (g_me == 0) return;
    Bytes x = message('X', 13); x[12] = (uint8_t)g_me;
    for (int v = 0; v < 3; v++)
        for (int i = 1; i <= kMaxPlayers; i++) if (i != g_me && g_p[i].on) send(x, g_p[i].ep);
}
int who_i_hear() { // whose game data arrives now (bit = player number)
    int m = 0;
    for (int i = 1; i <= kMaxPlayers; i++) if (i != g_me && alive(g_p[i]) && now_ms() - g_p[i].data < 3000) m |= 1 << i;
    return m;
}

void send_data(const Bytes& d, Player& q, int origin) {
    const int64_t now = now_ms();
    if (now - q.last[origin] > 2000 || q.since[origin] == 0) q.since[origin] = now;
    q.last[origin] = now;
    if (!q.pieces && now - q.signal_at < 3000 && !(q.receives & (1 << origin)) && now - q.since[origin] > 4000) q.pieces = true;
    const size_t total = (d.size() + kPiece - 1) / kPiece;
    if (!(q.pieces || d.size() > 60000) || total < 2 || total > 255) { send(d, q.ep); return; }
    g_piece_id++;
    for (size_t i = 0; i < total; i++) {
        const size_t a = d.size() * i / total, b = d.size() * (i + 1) / total;
        Bytes f = message('F', 17 + b - a);
        f[12] = (uint8_t)g_me; put16(&f[13], g_piece_id); f[15] = (uint8_t)i; f[16] = (uint8_t)total;
        memcpy(&f[17], &d[a], b - a);
        send(f, q.ep);
    }
}
bool join_pieces(const Bytes& p, const Endpoint& from, Bytes& out) {
    const int id = get16(&p[13]), i = p[15], total = p[16];
    if (total < 2 || i >= total) return false;
    auto m = std::find_if(g_pieces.begin(), g_pieces.end(), [&](const Pieces& x) { return x.id == id && x.from == from; });
    if (m == g_pieces.end() || (int)m->parts.size() != total) {
        Pieces n; n.from = from; n.id = id; n.missing = total; n.parts.resize(total);
        g_pieces.push_back(std::move(n));
        if (g_pieces.size() > 16) g_pieces.pop_front();
        m = std::prev(g_pieces.end());
    }
    if (!m->parts[i].empty()) return false;
    m->parts[i].assign(p.begin() + 17, p.end());
    if (--m->missing > 0) return false;
    out.clear();
    for (const Bytes& x : m->parts) out.insert(out.end(), x.begin(), x.end());
    g_pieces.erase(m);
    return out.size() > 20 && out[0] == 'R' && out[1] == '4' && out[2] == 'Q' && out[3] == 'D';
}

// ---------------------------------------------------------------- joining, on the host's side
void refuse(uint8_t why, const Endpoint& to) {
    Bytes n(17); n[0] = 'R'; n[1] = '4'; n[2] = 'Q'; n[3] = 'N'; n[12] = why; put32(&n[13], (uint32_t)kModVersion);
    send(n, to);
}
// ticket, your number, and for each player: number, on, ip, port, ping to the host, who; at the end, for each one: how their game
// is doing, whose data they get and how long ago they said so
void send_lists() {
    for (int i = 2; i <= kMaxPlayers; i++) {
        if (!alive(g_p[i]) || !g_p[i].ep.set()) continue;
        Bytes w = message('W', 13 + kMaxPlayers * 21); w[12] = (uint8_t)i;
        for (int k = 1; k <= kMaxPlayers; k++) {
            const Player& q = g_p[k]; uint8_t* o = &w[13 + (k - 1) * 18];
            o[0] = (uint8_t)k; o[1] = k == 1 || alive(q) ? 1 : 0;
            if (q.ep.set() && !q.ep.loopback()) { put32(o + 2, q.ep.ip); put16(o + 6, q.ep.port); }
            put16(o + 8, (uint16_t)(int16_t)(q.avg < 0 ? -1 : std::min(5000.0, std::nearbyint(q.avg))));
            memcpy(o + 10, q.cid, 8);
            uint8_t* z = &w[13 + kMaxPlayers * 18 + (k - 1) * 3];
            z[0] = (uint8_t)(k == 1 ? g_signals : q.signals); z[1] = (uint8_t)(k == 1 ? who_i_hear() : q.receives);
            z[2] = (uint8_t)(k == 1 ? 0 : std::min<int64_t>(255, (now_ms() - q.signal_at) / 100));
        }
        send(w, g_p[i].ep);
    }
}
void on_hello(const Bytes& p, const Endpoint& from) {
    if (p.size() < 40) return; // the answer is never larger than what came
    uint8_t num[8]; address_number(from, num);
    if (!same8(&p[24], num)) {
        Bytes c(p.begin(), p.begin() + 12); c[3] = 'C'; memcpy(&c[4], num, 8);
        send(c, from);
        return;
    }
    if ((int)get32(&p[12]) != kModVersion) { refuse(2, from); return; }
    uint8_t cid[8]; memcpy(cid, &p[16], 8);
    const int64_t now = now_ms();
    Player* seat = nullptr;
    for (int i = 2; i <= kMaxPlayers; i++) if (!zeros(g_p[i].cid) && same8(g_p[i].cid, cid)) seat = &g_p[i];
    if (!seat && p[32] >= 2 && p[32] <= kMaxPlayers && zeros(g_p[p[32]].cid)) seat = &g_p[p[32]]; // the host came back: each one asks for its number
    if (!seat) { // new: a seat never used, or else the one empty for longest (that of whoever just dropped is kept for a minute)
        for (int i = 2; i <= kMaxPlayers; i++) {
            Player& x = g_p[i];
            if (alive(x)) continue;
            if (!seat || (zeros(x.cid) && !zeros(seat->cid)) || (zeros(x.cid) == zeros(seat->cid) && x.seen < seat->seen)) seat = &x;
        }
        if (seat && !zeros(seat->cid) && now - seat->seen < kKeepSeatMs && seat->on) seat = nullptr;
    }
    if (!seat) { refuse(1, from); return; }
    if (!same8(seat->cid, cid)) {
        const int slot = seat->slot; const uint32_t w = seat->written;
        *seat = Player(); seat->slot = slot; seat->written = w; memcpy(seat->cid, cid, 8);
    }
    seat->ep = from; seat->on = true; seat->seen = now; seat->has_seq = seat->has_seq && now - seat->data < 3000;
    send_lists();
}

// ---------------------------------------------------------------- joining, on the guest's side
void send_hello() {
    if (!g_host.set()) return;
    Bytes h(40); h[0] = 'R'; h[1] = '4'; h[2] = 'Q'; h[3] = 'H';
    put32(&h[12], (uint32_t)kModVersion); memcpy(&h[16], g_cid, 8); memcpy(&h[24], g_challenge, 8); h[32] = g_before;
    g_hello_at = now_ms();
    send(h, g_host);
}
void on_list(const Bytes& p, const Endpoint& from) {
    if (p.size() < 13 + kMaxPlayers * 21 || p[12] < 2 || p[12] > kMaxPlayers) return;
    const int64_t now = now_ms();
    memcpy(g_ticket, &p[4], 8);
    g_me = g_before = p[12]; g_refused = 0; g_list_at = now; g_host = from;
    for (int k = 1; k <= kMaxPlayers; k++) {
        const uint8_t* o = &p[13 + (k - 1) * 18];
        Player& q = g_p[k];
        if (!same8(q.cid, o + 10)) { const uint32_t w = q.written; q = Player(); q.slot = k; q.written = w; memcpy(q.cid, o + 10, 8); }
        const bool on = o[1] == 1;
        if (on && !q.on) q.seen = now;
        q.on = on; q.host_ping = (int16_t)get16(o + 8);
        const uint8_t* z = &p[13 + kMaxPlayers * 18 + (k - 1) * 3];
        q.signals = z[0]; q.receives = z[1]; q.signal_at = z[2] == 255 ? kNever : now - z[2] * 100;
        if (k == 1) { q.ep = from; q.seen = now; }
        else {
            q.ep.ip = get32(o + 2); q.ep.port = get16(o + 6);
            if (on && k != g_me) q.seen = now; // the host is the one who says whether they are there
        }
    }
}

void on_data(Bytes& p, Player& q) {
    const uint32_t n = get32(&p[14]);
    const int64_t now = now_ms();
    if (q.has_seq && (int32_t)(n - q.seq) <= 0 && now - q.data < 3000) return; // repeated or late
    Bytes j;
    if (!inflate(&p[18], p.size() - 18, j)) return;
    if (g_hosting && p[13] != 0) { // pass it on to whoever the sender does not reach
        const int m = p[13]; p[13] = 0;
        for (int i = 2; i <= kMaxPlayers; i++) if ((m & (1 << i)) && i != q.slot && alive(g_p[i]) && g_p[i].ep.set()) send_data(p, g_p[i], q.slot);
    }
    q.seq = n; q.has_seq = true; q.data = q.seen = now;
    q.pending.swap(j); q.has_pending = true;
    SetEvent(g_arrived);
}

void handle(Bytes& p, const Endpoint& from) {
    const char type = (char)p[3];
    const bool from_host = g_host.set() && g_host.ip == from.ip;
    if (type == 'H') { if (g_hosting) on_hello(p, from); return; }
    if (type == 'C') { // the host wants to check that this address is really mine
        if (g_hosting || !from_host) return;
        memcpy(g_challenge, &p[4], 8); send_hello(); return;
    }
    if (type == 'N') {
        if (g_hosting || !from_host || p.size() < 17 || now_ms() - g_list_at < kAliveMs) return;
        g_refused = p[12] == 2 ? 2 : 1; g_their_version = (int)get32(&p[13]); return;
    }
    if (type == 'W') { if (!g_hosting && from_host) on_list(p, from); return; }
    // from here on, only for those in the session (they know the ticket)
    if (g_me == 0 || !same8(&p[4], g_ticket) || p.size() < 13) return;
    const int s = p[12];
    if (s < 1 || s > kMaxPlayers || s == g_me) return;
    Player& q = g_p[s];
    if (!q.on) return;
    if (g_hosting && !(q.ep == from)) return; // to the host, each one speaks only for itself
    if (type == 'F' && p.size() > 17) { Bytes t; if (join_pieces(p, from, t)) handle(t, from); return; }
    if (type == 'I' && p.size() >= 15 && g_hosting) { q.signals = p[13]; q.receives = p[14]; q.signal_at = q.seen = now_ms(); return; }
    if (type == 'P' && p.size() >= 21) {
        Bytes o = message('O', 21); o[12] = (uint8_t)g_me; memcpy(&o[13], &p[13], 8); send(o, from);
        q.seen = now_ms();
    } else if (type == 'O' && p.size() >= 21) {
        int64_t t; memcpy(&t, &p[13], 8);
        const double ms = (ticks() - t) * 1000.0 / ticks_per_second();
        if (ms < 0 || ms > 5000) return;
        q.ping = ms; q.avg = q.avg < 0 ? ms : q.avg * 0.8 + ms * 0.2; q.hist |= 1; q.seen = now_ms();
    } else if (type == 'X') {
        q.data = q.seen = kNever;
        if (g_hosting) q.on = false;
        else if (s == 1) { g_list_at = kNever; q.on = false; }
    } else if (type == 'D' && p.size() > 20) on_data(p, q);
}

void receive_loop() {
    Bytes buf(65536);
    for (;;) {
        sockaddr_in a{}; int an = sizeof a;
        const int n = recvfrom(g_udp, (char*)buf.data(), (int)buf.size(), 0, (sockaddr*)&a, &an);
        if (n < 0) { Sleep(1); continue; }
        if (n < 12 || buf[0] != 'R' || buf[1] != '4' || buf[2] != 'Q') {
            if (n == 12 && memcmp(buf.data(), "PING", 4) == 0) g_2p_at = now_ms();
            continue;
        }
        Endpoint e; e.ip = a.sin_addr.s_addr; e.port = ntohs(a.sin_port);
        if (is_steam(e)) continue;
        Bytes p(buf.begin(), buf.begin() + n);
        received(p, e);
    }
}

// hands the packets to the scripts from another thread, so receiving never waits for the disk
std::string counters() {
    std::string s = "{\"n\":[";
    for (int i = 1; i <= kMaxPlayers; i++) s += (i > 1 ? "," : "") + std::to_string(g_p[i].written);
    return s + "]}";
}
std::wstring remote_file(int i) { return data_file(("remote_" + std::to_string(i) + ".json").c_str()); }
void clear_files() {
    for (int i = 1; i <= kMaxPlayers; i++) write_whole(remote_file(i), to_bytes("{}"));
    std::string c; { Guard g(g_lock); c = counters(); }
    write_whole(data_file("remote_n.json"), to_bytes(c));
}
void writer_loop() {
    bool was = false;
    for (;;) {
        WaitForSingleObject(g_arrived, 200);
        const bool uses = channel::game_reads();
        if (uses && !was) clear_files(); // with the channel in use an old packet left in a .json must never count
        was = uses;
        bool any = false, file = false;
        for (int i = 1; i <= kMaxPlayers; i++) {
            Bytes p; uint32_t n;
            {
                Guard g(g_lock);
                if (!g_p[i].has_pending) continue;
                p.swap(g_p[i].pending); g_p[i].has_pending = false; n = ++g_p[i].written;
            }
            const bool fits = channel::player(i, n, p);
            if (!uses || !fits) { write_whole(remote_file(i), p); file = true; }
            any = true;
        }
        if (any) channel::beat();
        if (file) { std::string c; { Guard g(g_lock); c = counters(); } write_whole(data_file("remote_n.json"), to_bytes(c)); }
    }
}

// who this PC is: 8 random numbers drawn once and kept, so whoever drops comes back with the same player number
void load_cid() {
    static const char* hex = "0123456789ABCDEF";
    const std::wstring f = data_file("jogador.txt");
    Bytes b;
    if (read_file(f, b) && b.size() >= 16) {
        bool ok = true;
        for (int i = 0; i < 16 && ok; i++) {
            const char* c = (const char*)memchr(hex, b[i], 16);
            if (!c) ok = false; else g_cid[i / 2] = (uint8_t)(g_cid[i / 2] << 4 | (c - hex));
        }
        if (ok && !zeros(g_cid)) return;
    }
    random_bytes(g_cid, 8);
    std::string s;
    for (uint8_t x : g_cid) { s += hex[x >> 4]; s += hex[x & 15]; }
    write_whole(f, to_bytes(s));
}
int ping_of(int i) {
    const Player& q = g_p[i];
    if (g_me == 0 || i == g_me || !alive(q) || now_ms() - q.data > 3000) return -1;
    const double v = q.direct ? q.avg : (g_p[1].avg >= 0 && q.host_ping >= 0 ? g_p[1].avg + q.host_ping : -1);
    return v < 0 ? -1 : std::max(1, (int)std::nearbyint(v));
}
} // namespace

Endpoint steam_endpoint(uint16_t number) { Endpoint e; e.ip = 127u | 77u << 8; e.port = number; return e; }
bool is_steam(const Endpoint& e) { return (e.ip & 0xFFFF) == (127u | 77u << 8); }
bool parse_ip(const std::string& s, uint32_t* ip) {
    int part = 0, v = -1; uint32_t r = 0;
    for (size_t i = 0; i <= s.size(); i++) {
        if (i < s.size() && s[i] >= '0' && s[i] <= '9') { v = (v < 0 ? 0 : v) * 10 + (s[i] - '0'); if (v > 255) return false; }
        else if ((i == s.size() || s[i] == '.') && v >= 0 && part < 4) { r |= (uint32_t)v << (8 * part++); v = -1; }
        else return false;
    }
    if (part != 4) return false;
    *ip = r;
    return true;
}
std::string ip_text(uint32_t ip) {
    return std::to_string(ip & 255) + "." + std::to_string(ip >> 8 & 255) + "." + std::to_string(ip >> 16 & 255) + "." + std::to_string(ip >> 24);
}

bool bind_port() {
    if (g_udp == INVALID_SOCKET) {
        WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
        g_udp = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
        if (g_udp == INVALID_SOCKET) return false;
        // without this, a "port unreachable" from one PC makes the next receive fail
        BOOL no = FALSE; DWORD r = 0;
        WSAIoctl(g_udp, _WSAIOW(IOC_VENDOR, 12), &no, sizeof no, nullptr, 0, &r, nullptr, nullptr);
        int big = 1 << 21; setsockopt(g_udp, SOL_SOCKET, SO_RCVBUF, (const char*)&big, sizeof big);
        big = 1 << 20; setsockopt(g_udp, SOL_SOCKET, SO_SNDBUF, (const char*)&big, sizeof big);
    }
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons(kPort); a.sin_addr.s_addr = INADDR_ANY;
    return bind(g_udp, (sockaddr*)&a, sizeof a) == 0;
}
void start() {
    for (int i = 1; i <= kMaxPlayers; i++) g_p[i].slot = i;
    random_bytes(g_key, sizeof g_key);
    load_cid();
    // a number that always grows, also after a restart (less than 64 packets per second). 2026-01-01 in the unit of file times:
    g_seq = (uint32_t)((utc_100ns() - 134116992000000000LL) / 10000000 * 64);
    clear_files();
    start_thread(receive_loop, THREAD_PRIORITY_ABOVE_NORMAL);
    start_thread(writer_loop);
}
void host() {
    Guard g(g_lock);
    if (g_hosting) return;
    say_goodbye(); reset();
    random_bytes(g_ticket, 8);
    g_hosting = true; g_me = 1; memcpy(g_p[1].cid, g_cid, 8);
}
void join(const Endpoint& h) {
    Guard g(g_lock);
    if (!(g_host.set() && g_host.ip == h.ip)) g_before = 0;
    say_goodbye(); reset();
    g_hosting = false; g_host = h;
}
void leave() { Guard g(g_lock); say_goodbye(); reset(); g_hosting = false; }
void received(Bytes& p, const Endpoint& from) {
    if (p.size() < 12 || p[0] != 'R' || p[1] != '4' || p[2] != 'Q') return;
    Guard g(g_lock);
    handle(p, from);
}
void set_signals(int s) { Guard g(g_lock); g_signals = s; }

void keep_alive() {
    Guard g(g_lock);
    const int64_t now = now_ms();
    g_turn++;
    if (g_hosting) { if (g_turn % 2 == 0) send_lists(); }
    else if (g_host.set()) {
        if (now - g_list_at > 1500 && now - g_hello_at >= 450) send_hello();
        if (now - g_list_at > kAliveMs && g_me != 0) { g_me = 0; for (int i = 1; i <= kMaxPlayers; i++) g_p[i].on = false; } // the host is gone
    }
    if (g_me == 0) return;
    if (!g_hosting && g_turn % 2 == 0 && g_p[1].ep.set()) {
        Bytes s = message('I', 15); s[12] = (uint8_t)g_me; s[13] = (uint8_t)g_signals; s[14] = (uint8_t)who_i_hear();
        send(s, g_p[1].ep);
    }
    for (int i = 1; i <= kMaxPlayers; i++) if (i != g_me && alive(g_p[i])) g_had_company = true;
    for (int i = 1; i <= kMaxPlayers; i++) {
        Player& q = g_p[i];
        if (i == g_me || !q.ep.set() || !alive(q)) { q.direct = false; q.hist = 0; if (i != g_me) q.avg = q.ping = -1; continue; }
        q.hist = (q.hist << 1) & 0xFF; // the bit of this ping goes in when it comes back
        Bytes pg = message('P', 21); pg[12] = (uint8_t)g_me; const int64_t t = ticks(); memcpy(&pg[13], &t, 8);
        send(pg, q.ep);
        if (g_hosting || i == 1) { q.direct = true; continue; }
        int n = 0;
        for (int b = 1; b < 8; b++) if (q.hist & (1 << b)) n++;
        const double via = g_p[1].avg >= 0 && q.host_ping >= 0 ? g_p[1].avg + q.host_ping : 9999;
        q.direct = q.direct ? n >= 4 && q.avg <= via + 25 : n >= 6 && q.avg <= via + 10; // with slack, so it does not keep switching
    }
}
void send_packet(const Bytes& json) {
    const Bytes z = deflate(json);
    if (z.empty()) return;
    Guard g(g_lock);
    if (g_me == 0) return;
    Bytes d = message('D', 18 + z.size()); d[12] = (uint8_t)g_me; put32(&d[14], ++g_seq); memcpy(&d[18], z.data(), z.size());
    int pass = 0;
    for (int i = 2; i <= kMaxPlayers; i++) {
        if (i == g_me || !alive(g_p[i])) continue;
        if (g_p[i].ep.set() && (g_hosting || g_p[i].direct)) send_data(d, g_p[i], g_me);
        else if (!g_hosting) pass |= 1 << i; // no address (came through Steam) or not reachable: only through the host
    }
    if (!g_hosting && g_p[1].ep.set()) { d[13] = (uint8_t)pass; send_data(d, g_p[1], g_me); }
}

bool hosting() { Guard g(g_lock); return g_hosting; }
int me() { Guard g(g_lock); return g_me; }
int refused() { Guard g(g_lock); return g_refused; }
bool connected() {
    Guard g(g_lock);
    if (g_me == 0) return false;
    if (!g_hosting) return true;
    for (int i = 2; i <= kMaxPlayers; i++) if (alive(g_p[i])) return true;
    return false;
}
bool had_company() { Guard g(g_lock); return g_had_company; }
bool two_player_knocking() { return now_ms() - g_2p_at < 4000; }
int64_t waiting_ms() { Guard g(g_lock); return now_ms() - g_started_at; }
bool goes_to(const Endpoint& e) { Guard g(g_lock); return g_host == e; }
uint32_t host_ip() { Guard g(g_lock); return g_host.set() ? g_host.ip : 0; }
bool in_pieces() { Guard g(g_lock); for (int i = 1; i <= kMaxPlayers; i++) if (g_p[i].pieces) return true; return false; }
bool someone_listens() {
    Guard g(g_lock);
    if (g_me == 0) return false;
    for (int i = 1; i <= kMaxPlayers; i++) if (i != g_me && alive(g_p[i])) return true;
    return false;
}
std::string player_state(int i) {
    Guard g(g_lock);
    const Player& q = g_p[i]; const int64_t now = now_ms();
    if (g_me == 0 || i == g_me || !alive(q)) return "";
    if (now - q.data < 3000) return "ok";
    if (now - q.signal_at > 4000) return "ligando";
    if (!(q.signals & kOpen)) return "fechado";
    if (!(q.signals & kMod)) return "mod";
    return q.signals & kPlaying ? "chegando" : "menu";
}
std::string ping_json() {
    Guard g(g_lock);
    int worst = -1; std::string j;
    for (int i = 1; i <= kMaxPlayers; i++) { const int v = ping_of(i); worst = std::max(worst, v); j += (i > 1 ? "," : "") + std::to_string(v); }
    return "{\"ping\":" + std::to_string(worst) + ",\"j\":[" + j + "]}";
}
std::string status_json() {
    static const char* hex = "0123456789ABCDEF";
    Guard g(g_lock);
    std::string b; int n = 0;
    for (int i = 1; i <= kMaxPlayers; i++) {
        const Player& q = g_p[i]; const bool on = g_me != 0 && (i == g_me || alive(q));
        if (on) n++;
        std::string cid;
        for (uint8_t x : q.cid) { cid += hex[x >> 4]; cid += hex[x & 15]; }
        b += std::string(i > 1 ? "," : "") + "{\"k\":" + std::to_string(i) + ",\"on\":" + (on ? "1" : "0") + ",\"c\":\"" + cid + "\",\"p\":" + std::to_string(ping_of(i))
           + ",\"d\":" + (q.direct ? "1" : "0") + ",\"s\":\"" + player_state(i) + "\"}";
    }
    return "\"eu\":" + std::to_string(g_me) + ",\"max\":" + std::to_string(kMaxPlayers) + ",\"nq\":" + std::to_string(n) + ",\"motivo\":\""
        + (g_refused == 2 ? "versao" : g_refused == 1 ? "cheio" : "") + "\",\"vh\":" + std::to_string(g_their_version) + ",\"js\":[" + b + "]";
}
} // namespace net
