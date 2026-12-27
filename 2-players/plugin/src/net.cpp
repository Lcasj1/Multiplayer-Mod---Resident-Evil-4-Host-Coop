#include "net.h"
#include "channel.h"
#include "steam.h"
#include <algorithm>
#include <cmath>
#include <list>

namespace net {
namespace {
constexpr int64_t kFresh = 3000;         // nothing for this long = not there
constexpr int64_t kNever = -1000000;
constexpr int kPiece = 1000;

Mutex g_lock;
SOCKET g_udp = INVALID_SOCKET;
HANDLE g_arrived = CreateEventW(nullptr, FALSE, FALSE, nullptr);
bool g_hosting = false;
Endpoint g_partner;                      // where the partner is; when hosting, nobody until someone passes the check
int64_t g_partner_at = kNever;           // host: last packet from the partner
int64_t g_pc_at = kNever, g_pc_since = kNever; // last answer of the partner's PC, and since when it answers
int64_t g_data_at = kNever, g_info_at = kNever, g_started_at = 0;
int g_their_version = 0, g_their_signals = 0;
double g_ping = -1, g_avg = -1;
bool g_pieces = false;                   // only small pieces reach them
int64_t g_sending_since = -1, g_sent_at = kNever;
uint16_t g_piece_id = 0;
uint8_t g_key[16];
Bytes g_pending; bool g_has_pending = false; // newest packet not yet handed to the scripts

struct Pieces { int id = 0, missing = 0; std::vector<Bytes> parts; };
std::list<Pieces> g_parts;

bool fresh(int64_t at) { return now_ms() - at < kFresh; }
bool starts(const Bytes& p, const char* s) { return p.size() >= 12 && memcmp(p.data(), s, 4) == 0; }
Bytes message(const char* type) { Bytes b(12); memcpy(b.data(), type, 4); return b; }
void send(const Bytes& b, const Endpoint& to) {
    if (!to.set()) return;
    if (is_steam(to)) { steam::send(to.port, b.data(), b.size()); return; }
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons(to.port); a.sin_addr.s_addr = to.ip;
    sendto(g_udp, (const char*)b.data(), (int)b.size(), 0, (sockaddr*)&a, sizeof a);
}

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

// another partner: nothing of the one before may count for the new one
void reset() {
    g_partner_at = g_pc_at = g_pc_since = g_data_at = g_info_at = g_sent_at = kNever;
    g_ping = g_avg = -1; g_their_version = g_their_signals = 0;
    g_pieces = false; g_sending_since = -1; g_parts.clear();
    g_pending.clear(); g_has_pending = false;
    g_started_at = now_ms();
}
void answered() { const int64_t now = now_ms(); if (!fresh(g_pc_at)) g_pc_since = now; g_pc_at = now; }

// true = this packet is from the partner
bool accept(const Bytes& p, const Endpoint& from) {
    if (!g_hosting) return g_partner.set() && g_partner.ip == from.ip;
    const int64_t now = now_ms();
    const bool current = g_partner == from;
    // there is an active partner: only the same address may change port (the game was opened again)
    if (!current && g_partner.set() && g_partner.ip != from.ip && now - g_partner_at < 5000) return false;
    if (p.size() < 12) return false; // the answer is never larger than what came
    uint8_t num[8]; address_number(from, num);
    if (starts(p, "PONG") && memcmp(&p[4], num, 8) == 0) { // this PONG is only the handshake, it does not measure the ping
        if (!current) { reset(); answered(); g_partner = from; }
        g_partner_at = now;
        return false;
    }
    if (current) { g_partner_at = now; return true; }
    Bytes c = message("PING"); memcpy(&c[4], num, 8);
    send(c, from);
    return false;
}

bool join_pieces(const Bytes& p, Bytes& out) {
    const int id = p[4] | p[5] << 8, i = p[6], total = p[7];
    if (total < 2 || i >= total) return false;
    auto m = std::find_if(g_parts.begin(), g_parts.end(), [&](const Pieces& x) { return x.id == id; });
    if (m == g_parts.end() || (int)m->parts.size() != total) {
        Pieces n; n.id = id; n.missing = total; n.parts.resize(total);
        g_parts.push_back(std::move(n));
        if (g_parts.size() > 4) g_parts.pop_front();
        m = std::prev(g_parts.end());
    }
    if (!m->parts[i].empty()) return false;
    m->parts[i].assign(p.begin() + 8, p.end());
    if (--m->missing > 0) return false;
    out.clear();
    for (const Bytes& x : m->parts) out.insert(out.end(), x.begin(), x.end());
    g_parts.erase(g_parts.begin(), std::next(m)); // the ones older than it no longer matter
    return true;
}

void handle(const Bytes& packet, const Endpoint& from) {
    if (!accept(packet, from)) return;
    answered();
    Bytes whole; const Bytes* p = &packet;
    if (starts(packet, "PART")) { if (packet.size() < 13 || !join_pieces(packet, whole)) return; p = &whole; }
    if (starts(*p, "PING")) {
        Bytes o(p->begin(), p->begin() + 12); o[1] = 'O'; // goes back as PONG, with the same time
        send(o, g_partner);
    } else if (starts(*p, "PONG")) {
        int64_t t; memcpy(&t, &(*p)[4], 8);
        const double ms = (double)(ticks() - t) * 1000.0 / (double)ticks_per_second();
        if (ms >= 0 && ms < 5000) { g_ping = ms; g_avg = g_avg < 0 ? ms : g_avg * 0.8 + ms * 0.2; }
    } else if (p->size() == 12 && starts(*p, "INF1")) {
        g_their_version = (*p)[4] | (*p)[5] << 8; g_their_signals = (*p)[6]; g_info_at = now_ms();
    } else if (p->size() > 12 && p->front() == '{' && p->back() == '}') {
        g_pending = *p; g_has_pending = true; g_data_at = now_ms();
        SetEvent(g_arrived);
    }
}

void receive_loop() {
    Bytes buf(65536);
    for (;;) {
        sockaddr_in a{}; int an = sizeof a;
        const int n = recvfrom(g_udp, (char*)buf.data(), (int)buf.size(), 0, (sockaddr*)&a, &an);
        if (n < 0) { Sleep(1); continue; }
        if (n < 12) continue;
        Endpoint e; e.ip = a.sin_addr.s_addr; e.port = ntohs(a.sin_port);
        if (is_steam(e)) continue;
        received(Bytes(buf.begin(), buf.begin() + n), e);
    }
}

// hands the packets to the scripts from another thread, so receiving never waits for the disk
void clear_files() {
    write_whole(data_file("remote.json"), to_bytes("{}"));
    write_whole(data_file("remote_n.json"), to_bytes("{\"n\":0}"));
}
void writer_loop() {
    bool was = false; uint32_t n = 0;
    for (;;) {
        WaitForSingleObject(g_arrived, 200);
        const bool uses = channel::game_reads();
        if (uses && !was) clear_files(); // with the channel in use an old packet left in a .json must never count
        was = uses;
        Bytes p;
        {
            Guard g(g_lock);
            if (!g_has_pending) continue;
            p.swap(g_pending); g_has_pending = false;
        }
        n++;
        const bool fits = channel::partner(n, p);
        if ((!uses || !fits) && write_whole(data_file("remote.json"), p))
            write_whole(data_file("remote_n.json"), to_bytes("{\"n\":" + std::to_string(n) + "}"));
        channel::beat(); // only after the file: a packet too large for the channel is read from there
    }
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
        // without this, a "port unreachable" from the other PC makes the next receive fail
        BOOL no = FALSE; DWORD r = 0;
        WSAIoctl(g_udp, _WSAIOW(IOC_VENDOR, 12), &no, sizeof no, nullptr, 0, &r, nullptr, nullptr);
        int big = 1 << 20; setsockopt(g_udp, SOL_SOCKET, SO_RCVBUF, (const char*)&big, sizeof big);
    }
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons(kPort); a.sin_addr.s_addr = INADDR_ANY;
    return bind(g_udp, (sockaddr*)&a, sizeof a) == 0;
}
void start() {
    random_bytes(g_key, sizeof g_key);
    { Guard g(g_lock); reset(); }
    clear_files();
    start_thread(receive_loop, THREAD_PRIORITY_ABOVE_NORMAL);
    start_thread(writer_loop);
}
void host() { Guard g(g_lock); g_hosting = true; g_partner = Endpoint(); reset(); }
void join(const Endpoint& h) { Guard g(g_lock); g_hosting = false; g_partner = h; reset(); }
void leave() { Guard g(g_lock); g_hosting = false; g_partner = Endpoint(); reset(); }
void received(const Bytes& p, const Endpoint& from) { Guard g(g_lock); handle(p, from); }

void keep_alive() {
    Guard g(g_lock);
    if (!g_partner.set()) return;
    Bytes p = message("PING"); const int64_t t = ticks(); memcpy(&p[4], &t, 8);
    send(p, g_partner);
}
void send_info(int signals) {
    Guard g(g_lock);
    if (!g_partner.set()) return;
    Bytes p = message("INF1"); p[4] = kModVersion & 255; p[5] = kModVersion >> 8;
    p[6] = (uint8_t)(signals | kKnowsPieces | (fresh(g_pc_at) && fresh(g_data_at) ? kReceiving : 0));
    send(p, g_partner);
}
void send_packet(const Bytes& d) {
    Guard g(g_lock);
    if (!g_partner.set() || d.size() <= 12) return;
    const int64_t now = now_ms();
    if (g_sending_since < 0 || now - g_sent_at > 2000) g_sending_since = now;
    g_sent_at = now;
    const bool knows = fresh(g_info_at) && (g_their_signals & kKnowsPieces);
    if (knows && !g_pieces && !(g_their_signals & kReceiving) && now - g_sending_since > 4000) g_pieces = true;
    const size_t total = (d.size() + kPiece - 1) / kPiece;
    if (!knows || !(g_pieces || d.size() > 60000) || total > 255 || total < 2) { send(d, g_partner); return; }
    g_piece_id++;
    for (size_t i = 0; i < total; i++) {
        const size_t a = d.size() * i / total, b = d.size() * (i + 1) / total;
        Bytes f(8 + b - a);
        memcpy(&f[0], "PART", 4); f[4] = g_piece_id & 255; f[5] = g_piece_id >> 8; f[6] = (uint8_t)i; f[7] = (uint8_t)total;
        memcpy(&f[8], &d[a], b - a);
        send(f, g_partner);
    }
}

bool hosting() { Guard g(g_lock); return g_hosting; }
bool has_partner() { Guard g(g_lock); return g_partner.set(); }
bool linked() { Guard g(g_lock); return g_partner.set() && fresh(g_pc_at); }
bool receiving() { Guard g(g_lock); return g_partner.set() && fresh(g_pc_at) && fresh(g_data_at); }
int their_signals() { Guard g(g_lock); return fresh(g_info_at) ? g_their_signals : fresh(g_pc_since) ? -2 : -1; }
int their_version() { Guard g(g_lock); return g_partner.set() && fresh(g_pc_at) && fresh(g_info_at) ? g_their_version : 0; }
int64_t waiting_ms() { Guard g(g_lock); return now_ms() - g_started_at; }
bool goes_to(const Endpoint& e) { Guard g(g_lock); return g_partner == e; }
uint32_t partner_ip() { Guard g(g_lock); return g_partner.set() ? g_partner.ip : 0; }
bool in_pieces() { Guard g(g_lock); return g_pieces; }
std::string ping_json() { // average, last one, and ms since the last packet of the partner's game
    Guard g(g_lock);
    const bool on = fresh(g_data_at);
    const auto whole = [&](double v) { return std::to_string(on && v >= 0 ? std::max(1, (int)std::nearbyint(v)) : -1); };
    return "{\"ping\":" + whole(g_avg) + ",\"ult\":" + whole(g_ping) + ",\"sem\":" + std::to_string(g_data_at == kNever ? -1 : now_ms() - g_data_at) + "}";
}
} // namespace net
