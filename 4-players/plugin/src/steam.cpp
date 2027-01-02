#include "steam.h"
#include "net.h"
#include <algorithm>
#include <cstdio>
#include <deque>
#include <map>

namespace steam {
namespace {
// ---------------------------------------------------------------- the part of steam_api64.dll used here (its flat C interface)
struct ConfigValue { int32_t what; int32_t type; int64_t value; };          // SteamNetworkingConfigValue_t with an int32
struct Message { void* data; int32_t size; };                               // start of SteamNetworkingMessage_t
struct GamePlayed { uint64_t game; uint32_t ip; uint16_t port, query_port; uint64_t lobby; }; // FriendGameInfo_t
struct ConnectionInfo { uint8_t raw[1024]; int32_t at(int o) const { int32_t v; memcpy(&v, raw + o, 4); return v; } }; // SteamNetConnectionInfo_t (696 bytes)
constexpr int kInfoListen = 144, kInfoTheirPop = 168, kInfoRelayPop = 172, kInfoState = 176, kInfoReason = 180, kInfoText = 184;

#define STEAM_FUNCTIONS(X) \
    X(int, SteamAPI_GetHSteamUser, ()) \
    X(void, SteamAPI_RegisterCallback, (void*, int)) \
    X(void*, SteamAPI_SteamUser_v021, ()) \
    X(void*, SteamAPI_SteamFriends_v017, ()) \
    X(void*, SteamAPI_SteamMatchmaking_v009, ()) \
    X(void*, SteamAPI_SteamUtils_v010, ()) \
    X(void*, SteamAPI_SteamNetworkingUtils_SteamAPI_v004, ()) \
    X(void*, SteamAPI_SteamNetworkingSockets_SteamAPI_v012, ()) \
    X(uint64_t, SteamAPI_ISteamUser_GetSteamID, (void*)) \
    X(bool, SteamAPI_ISteamUser_BLoggedOn, (void*)) \
    X(const char*, SteamAPI_ISteamFriends_GetPersonaName, (void*)) \
    X(int, SteamAPI_ISteamFriends_GetFriendCount, (void*, int)) \
    X(uint64_t, SteamAPI_ISteamFriends_GetFriendByIndex, (void*, int, int)) \
    X(int, SteamAPI_ISteamFriends_GetFriendPersonaState, (void*, uint64_t)) \
    X(const char*, SteamAPI_ISteamFriends_GetFriendPersonaName, (void*, uint64_t)) \
    X(bool, SteamAPI_ISteamFriends_GetFriendGamePlayed, (void*, uint64_t, GamePlayed*)) \
    X(int, SteamAPI_ISteamFriends_GetMediumFriendAvatar, (void*, uint64_t)) \
    X(bool, SteamAPI_ISteamUtils_GetImageSize, (void*, int, uint32_t*, uint32_t*)) \
    X(bool, SteamAPI_ISteamUtils_GetImageRGBA, (void*, int, uint8_t*, int)) \
    X(uint64_t, SteamAPI_ISteamMatchmaking_CreateLobby, (void*, int, int)) \
    X(uint64_t, SteamAPI_ISteamMatchmaking_JoinLobby, (void*, uint64_t)) \
    X(void, SteamAPI_ISteamMatchmaking_LeaveLobby, (void*, uint64_t)) \
    X(bool, SteamAPI_ISteamMatchmaking_InviteUserToLobby, (void*, uint64_t, uint64_t)) \
    X(int, SteamAPI_ISteamMatchmaking_GetNumLobbyMembers, (void*, uint64_t)) \
    X(uint64_t, SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex, (void*, uint64_t, int)) \
    X(uint64_t, SteamAPI_ISteamMatchmaking_GetLobbyOwner, (void*, uint64_t)) \
    X(bool, SteamAPI_ISteamMatchmaking_SetLobbyData, (void*, uint64_t, const char*, const char*)) \
    X(const char*, SteamAPI_ISteamMatchmaking_GetLobbyData, (void*, uint64_t, const char*)) \
    X(bool, SteamAPI_ISteamMatchmaking_RequestLobbyData, (void*, uint64_t)) \
    X(void, SteamAPI_ISteamMatchmaking_SetLobbyMemberData, (void*, uint64_t, const char*, const char*)) \
    X(const char*, SteamAPI_ISteamMatchmaking_GetLobbyMemberData, (void*, uint64_t, uint64_t, const char*)) \
    X(void, SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess, (void*)) \
    X(int, SteamAPI_ISteamNetworkingUtils_GetRelayNetworkStatus, (void*, void*)) \
    X(int, SteamAPI_ISteamNetworkingUtils_GetPOPCount, (void*)) \
    X(int, SteamAPI_ISteamNetworkingUtils_GetPOPList, (void*, uint32_t*, int)) \
    X(int, SteamAPI_ISteamNetworkingUtils_GetDirectPingToPOP, (void*, uint32_t)) \
    X(uint32_t, SteamAPI_ISteamNetworkingSockets_CreateListenSocketP2P, (void*, int, int, const ConfigValue*)) \
    X(bool, SteamAPI_ISteamNetworkingSockets_CloseListenSocket, (void*, uint32_t)) \
    X(uint32_t, SteamAPI_ISteamNetworkingSockets_ConnectP2P, (void*, const uint8_t*, int, int, const ConfigValue*)) \
    X(int, SteamAPI_ISteamNetworkingSockets_AcceptConnection, (void*, uint32_t)) \
    X(bool, SteamAPI_ISteamNetworkingSockets_CloseConnection, (void*, uint32_t, int, const char*, bool)) \
    X(int, SteamAPI_ISteamNetworkingSockets_SendMessageToConnection, (void*, uint32_t, const void*, uint32_t, int, int64_t*)) \
    X(int, SteamAPI_ISteamNetworkingSockets_ReceiveMessagesOnConnection, (void*, uint32_t, Message**, int)) \
    X(bool, SteamAPI_ISteamNetworkingSockets_GetConnectionInfo, (void*, uint32_t, ConnectionInfo*)) \
    X(int, SteamAPI_ISteamNetworkingSockets_GetConnectionRealTimeStatus, (void*, uint32_t, void*, int, void*)) \
    X(void, SteamAPI_SteamNetworkingMessage_t_Release, (Message*))

struct Api {
#define X(ret, name, args) ret (*name) args = nullptr;
    STEAM_FUNCTIONS(X)
#undef X
} api;

enum { kNothing, kReady, kMissing };
int load_api() { // only looks at the copy the game loaded; never loads one
    HMODULE h = GetModuleHandleW(L"steam_api64.dll");
    if (!h) return kNothing;
    bool ok = true;
#define X(ret, name, args) \
    { FARPROC p = GetProcAddress(h, #name); memcpy(&api.name, &p, sizeof p); if (!p) ok = false; }
    STEAM_FUNCTIONS(X)
#undef X
    return ok ? kReady : kMissing;
}

// ---------------------------------------------------------------- callbacks
// The game calls SteamAPI_RunCallbacks, and Steam hands its events to every object registered. The object only copies the event to a
// queue; the thread below deals with it. The layout is the one of CCallbackBase, written out so any compiler makes the same.
struct Event { int what; Bytes data; };
Mutex g_events_lock;
std::deque<Event> g_events;
struct Callback { const void* const* table; uint8_t flags; int32_t what; int32_t size; };
void on_event(Callback* self, void* p) {
    if (!p) return;
    Event e; e.what = self->what; e.data.assign((uint8_t*)p, (uint8_t*)p + self->size);
    Guard g(g_events_lock);
    if (g_events.size() < 256) g_events.push_back(std::move(e));
}
void on_result(Callback* self, void* p, bool failed, uint64_t) { if (!failed) on_event(self, p); }
int on_size(Callback* self) { return self->size; }
const void* const kTable[3] = { (const void*)on_result, (const void*)on_event, (const void*)on_size };
enum { kJoinRequested = 333, kInvite = 503, kLobbyEnter = 504, kLobbyChat = 506, kLobbyCreated = 513, kConnection = 1221 };
Callback g_callbacks[] = {
    { kTable, 0, kJoinRequested, 16 }, { kTable, 0, kInvite, 24 }, { kTable, 0, kLobbyEnter, 24 },
    { kTable, 0, kLobbyChat, 32 }, { kTable, 0, kLobbyCreated, 16 }, { kTable, 0, kConnection, 712 },
};
volatile LONG g_api_state = kNothing; // kReady = the callbacks are registered
void on_game_frame() {
    // Runs on the game's main thread, because Steam's list of callbacks has no lock of its own. Once done it does nothing more.
    if (g_api_state != kNothing) return;
    static int wait = 0;
    if (wait-- > 0) return;
    wait = 30;
    const int s = load_api();
    if (s == kMissing) { InterlockedExchange(&g_api_state, kMissing); return; }
    if (s != kReady || api.SteamAPI_GetHSteamUser() == 0) return; // the game has not started Steam yet
    for (Callback& c : g_callbacks) api.SteamAPI_RegisterCallback(&c, c.what);
    InterlockedExchange(&g_api_state, kReady);
}

// ---------------------------------------------------------------- the Steam thread
constexpr uint64_t kGame = 2050650;
constexpr int kChannel = 2741;                      // virtual port only of the mod
const char* const kLobbyKey = "re4coop";
const char* const kLobbyVersion = "4p18";           // only the same version gets in
// Anyone in the room can invite through Steam. Who arrives reads here who hosts, instead of trusting Steam's "owner": when the host leaves,
// Steam hands the room to a guest, and the new one would keep calling someone who does not host. "0" = the host is gone
const char* const kHostKey = "re4host";
constexpr int kGuests = 3;
constexpr int kSendNow = 1 | 4;                     // NoNagle, NoDelay: what cannot go now is dropped, the next packet is newer

void* g_user; void* g_friends; void* g_lobbies; void* g_utils; void* g_netutils; void* g_sockets;
uint64_t g_my_id;

using Words = std::vector<std::string>;
Mutex g_queue_lock;
std::deque<Words> g_news;                           // Steam thread -> step()
std::deque<Words> g_orders;                         // step() -> Steam thread
void say(Words w) { Guard g(g_queue_lock); g_news.push_back(std::move(w)); }
void log(const std::string& s) { say({ "log", s }); }
void order(Words w) { Guard g(g_queue_lock); g_orders.push_back(std::move(w)); }

// The guest always starts the connection; the host only accepts.
struct Link {
    uint64_t id = 0; uint8_t identity[136] = {};
    uint16_t number = 0;                            // its address for net.cpp
    uint32_t con = 0;                               // the connection of now; 0 = none
    int64_t seen = 0, joined = 0, opened = 0, up_at = 0, next = 0;
    int state = 0, reason = 0, tries = 0; volatile LONG sent = 0; int got = 0;
    bool tried = false;                             // there was already some connection with this one
    bool relay = false;                             // true = only through Steam's servers, without trying the direct way
    std::string told, step, name;
};
Mutex g_links_lock;                                 // held to change the list or a connection number, and while sending
std::vector<Link*> g_links;
uint16_t g_next_number = 0;

bool g_hosting = false, g_creating = false, g_no_network = false;
uint64_t g_lobby = 0, g_owner = 0;                  // owner = who hosts, when I am the guest
uint64_t g_entering = 0;
uint64_t g_back_to = 0;                             // hosting: the room Steam took me out of. I go back to it, because the invites already sent are for it
int64_t g_entering_at = 0, g_creating_at = -100000, g_searched_at = 0;
std::vector<uint64_t> g_to_invite;
uint32_t g_listen = 0;
struct Waiting { uint32_t con; uint64_t id; int64_t at; };
std::vector<Waiting> g_waiting;

template <class T> T peek(const Bytes& b, size_t o) { T v{}; if (o + sizeof v <= b.size()) memcpy(&v, &b[o], sizeof v); return v; }

std::string text(const char* p) {
    std::string s;
    for (int i = 0; p && i < 512 && p[i]; i++) s += (unsigned char)p[i] < 32 || p[i] == 127 ? ' ' : p[i];
    size_t a = s.find_first_not_of(' '), b = s.find_last_not_of(' ');
    return a == std::string::npos ? "" : s.substr(a, b - a + 1);
}
// the font of the menu only has Latin, Greek and Cyrillic letters: fancy letters become plain ones, emoji and the rest go away
std::string plain(const std::string& s) {
    std::wstring w = wide(s);
    if (!w.empty()) {
        int n = NormalizeString(NormalizationKC, w.data(), (int)w.size(), nullptr, 0);
        if (n > 0) { std::wstring k(n, L'\0'); n = NormalizeString(NormalizationKC, w.data(), (int)w.size(), &k[0], n); if (n > 0) { k.resize(n); w = k; } }
    }
    std::wstring o;
    for (wchar_t c : w) {
        const bool ok = (c >= ' ' && c < 0x7f) || (c >= 0xa1 && c < 0x300 && c != 0xad) || (c >= 0x370 && c < 0x530) || (c >= 0x1e00 && c < 0x2000) || (c >= 0x3041 && c < 0x3100) || (c >= 0x4e00 && c < 0xa000) || (c >= 0xac00 && c < 0xd7a4)
            || (c >= 0x2013 && c < 0x2027) || c == 0x20ac || c == 0x2122;
        const bool space = c == ' ' || (!ok && (c == 0xa0 || c == 0x3000 || (c >= 0x2000 && c <= 0x200a)));
        if (space) { if (!o.empty() && o.back() != ' ') o += L' '; }
        else if (ok) o += c;
    }
    while (!o.empty() && o.back() == ' ') o.pop_back();
    return utf8(o);
}
std::string name_of(uint64_t id) {
    const std::string s = plain(text(api.SteamAPI_ISteamFriends_GetFriendPersonaName(g_friends, id)));
    return s.empty() || s == "[unknown]" ? "#" + std::to_string(id % 10000) : s; // a friend of a friend: Steam sends the name a little later
}

// Photos: the game menu cannot open pictures, only draw rectangles. The Steam photo becomes a 32 x 32 grid inside a circle, joining
// neighbours of similar colour, with at most 360 rectangles. Each one: x, y, width, height (as letters) and the colour.
constexpr int kSide = 32;
std::deque<uint64_t> g_want_photo;
std::map<uint64_t, int> g_photo;
std::string rectangles(const Bytes& b, int w, int h) {
    static int c[kSide * kSide][3]; static bool outside[kSide * kSide];
    memset(c, 0, sizeof c);
    for (int y = 0; y < kSide; y++) for (int x = 0; x < kSide; x++) {
        const int k = y * kSide + x; int n = 0;
        const double dx = x + 0.5 - kSide / 2.0, dy = y + 0.5 - kSide / 2.0;
        outside[k] = dx * dx + dy * dy > kSide * kSide / 4.0;
        for (int v = y * h / kSide; v < std::max(y * h / kSide + 1, (y + 1) * h / kSide); v++)
            for (int u = x * w / kSide; u < std::max(x * w / kSide + 1, (x + 1) * w / kSide); u++) { n++; for (int i = 0; i < 3; i++) c[k][i] += b[(v * w + u) * 4 + i]; }
        for (int i = 0; i < 3; i++) c[k][i] /= n;
    }
    for (int slack = 6;; slack += 5) {
        std::string s; bool done[kSide * kSide]; memcpy(done, outside, sizeof done);
        int total = 0;
        auto alike = [&](int k, int q) { return !done[q] && abs(c[k][0] - c[q][0]) <= slack && abs(c[k][1] - c[q][1]) <= slack && abs(c[k][2] - c[q][2]) <= slack; };
        for (int k = 0; k < kSide * kSide; k++) {
            if (done[k]) continue;
            const int x = k % kSide, y = k / kSide; int lw = 1, lh = 1;
            while (x + lw < kSide && alike(k, k + lw)) lw++;
            while (y + lh < kSide) { bool t = true; for (int i = 0; i < lw && t; i++) t = alike(k, k + lh * kSide + i); if (!t) break; lh++; }
            int r = 0, g = 0, a = 0;
            for (int v = 0; v < lh; v++) for (int u = 0; u < lw; u++) { const int q = k + v * kSide + u; done[q] = true; r += c[q][0]; g += c[q][1]; a += c[q][2]; }
            const int m = lw * lh; total++;
            char t[16]; wsprintfA(t, "%c%c%c%c%06x", '0' + x, '0' + y, '0' + lw, '0' + lh, (r / m) << 16 | (g / m) << 8 | (a / m));
            s += t;
        }
        if (total <= 360) return s;
    }
}
void one_photo() {
    if (g_want_photo.empty()) return;
    const uint64_t id = g_want_photo.front(); g_want_photo.pop_front();
    const int f = api.SteamAPI_ISteamFriends_GetMediumFriendAvatar(g_friends, id);
    uint32_t w = 0, h = 0;
    if (f <= 0 || !api.SteamAPI_ISteamUtils_GetImageSize(g_utils, f, &w, &h) || w < kSide || h < kSide || w > 256 || h > 256) {
        if (g_photo[id]++ < 20) g_want_photo.push_back(id); // Steam is still fetching it
        return;
    }
    Bytes b(w * h * 4);
    if (api.SteamAPI_ISteamUtils_GetImageRGBA(g_utils, f, b.data(), (int)b.size())) say({ "foto", std::to_string(id), rectangles(b, (int)w, (int)h) });
}

// ---------------------------------------------------------------- packets
void receive_packets() {
    static Message* m[64];
    for (size_t i = 0; i < g_links.size(); i++) {
        Link* x = g_links[i];
        if (x->con == 0) continue;
        const int n = api.SteamAPI_ISteamNetworkingSockets_ReceiveMessagesOnConnection(g_sockets, x->con, m, 64);
        for (int k = 0; k < n; k++) {
            const int size = m[k]->size;
            if (size > 0 && size <= 65507) {
                Bytes b((uint8_t*)m[k]->data, (uint8_t*)m[k]->data + size);
                x->seen = now_ms(); x->got++;
                net::received(b, net::steam_endpoint(x->number));
            }
            api.SteamAPI_SteamNetworkingMessage_t_Release(m[k]);
        }
    }
}

// ---------------------------------------------------------------- connection
void hang_up(uint32_t con, int reason, const char* why) { if (con) api.SteamAPI_ISteamNetworkingSockets_CloseConnection(g_sockets, con, reason, why, false); }
void set_con(Link* x, uint32_t con) { Guard g(g_links_lock); x->con = con; }
std::string which(Link* x) { // in the log the position in the room, never the account number
    if (g_links.size() < 2) return "";
    return "conv " + std::to_string(std::find(g_links.begin(), g_links.end(), x) - g_links.begin() + 1) + ": ";
}
Link* find_link(uint64_t id) { for (Link* x : g_links) if (x->id == id) return x; return nullptr; }
bool in_room(uint64_t id) {
    if (g_lobby == 0) return false;
    const int n = api.SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(g_lobbies, g_lobby);
    for (int i = 0; i < n; i++) if (api.SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(g_lobbies, g_lobby, i) == id) return true;
    return false;
}
void drop(Link* x) {
    const uint32_t c = x->con;
    { Guard g(g_links_lock); g_links.erase(std::find(g_links.begin(), g_links.end(), x)); }
    hang_up(c, 1000, "saiu");
    delete x;
}
void drop_all() { while (!g_links.empty()) drop(g_links.back()); }
void add_link(uint64_t id) {
    if (find_link(id)) return;
    if (!g_hosting) drop_all();
    else if (g_links.size() >= (size_t)kGuests) return;
    Link* x = new Link();
    x->id = id; x->seen = x->joined = now_ms();
    x->identity[0] = 16; x->identity[4] = 8; memcpy(x->identity + 8, &id, 8); // SteamNetworkingIdentity: a Steam account
    if (++g_next_number == 0) g_next_number = 1;
    x->number = g_next_number;
    { Guard g(g_links_lock); g_links.push_back(x); }
    x->name = name_of(id);
    say({ "parceiro", g_hosting ? "h" : "c", std::to_string(id), std::to_string(x->number), x->name });
}
// The standard ceiling (256 KB/s) is close to what a full scene uses; this only raises the ceiling, it does not send more.
int options(ConfigValue* o, bool relay_only) {
    o[0] = { 11, 1, 2 << 20 }; o[1] = { 10, 1, 2 << 20 };  // SendRateMax, SendRateMin
    o[2] = { 104, 1, 0 };                                   // P2P_Transport_ICE_Enable = 0: only through the servers
    return relay_only ? 3 : 2;
}
void listen(bool yes) {
    if (yes && g_listen == 0) { ConfigValue o[3]; const int n = options(o, false); g_listen = api.SteamAPI_ISteamNetworkingSockets_CreateListenSocketP2P(g_sockets, kChannel, n, o); }
    else if (!yes && g_listen != 0) { api.SteamAPI_ISteamNetworkingSockets_CloseListenSocket(g_sockets, g_listen); g_listen = 0; }
}
void accept(uint32_t con, uint64_t id) {
    add_link(id);
    Link* x = find_link(id);
    if (!x) { hang_up(con, 1004, "sala cheia"); return; }
    if (x->con != 0 && x->con != con) hang_up(x->con, 1000, "trocou"); // the guest started another one: the old one no longer counts
    const int r = api.SteamAPI_ISteamNetworkingSockets_AcceptConnection(g_sockets, con);
    x->tried = true; x->sent = 0; x->got = 0; x->state = 1; x->opened = now_ms(); set_con(x, r == 1 ? con : 0);
    log(which(x) + "aceitei a ligacao" + (r == 1 ? "" : ", resultado " + std::to_string(r)));
    if (r != 1) hang_up(con, 1000, "nao aceitou");
}
std::string no_addresses(const std::string& s) { // runs of 7 or more of [0-9a-fA-F:.] become *
    std::string o, run;
    for (size_t i = 0; i <= s.size(); i++) {
        const char c = i < s.size() ? s[i] : '\0';
        if (c && strchr("0123456789abcdefABCDEF:.", c)) { run += c; continue; }
        o += run.size() >= 7 ? "*" : run; run.clear();
        if (c) o += c;
    }
    return o;
}
// own reasons (1001 to 1004 travel to the other side): 1 = took too long, 2 = connected but nothing arrived, 1003 = not in the room, 1004 = full
void look_after(Link* x, int64_t now) {
    static ConnectionInfo info;
    if (x->con != 0) {
        const bool has = api.SteamAPI_ISteamNetworkingSockets_GetConnectionInfo(g_sockets, x->con, &info);
        const int e = has ? info.at(kInfoState) : 0; int why = 0;
        if (e != x->state) { x->state = e; if (e == 3) x->up_at = x->seen = now; }
        if (e == 0 || e == 4 || e == 5) why = has && info.at(kInfoReason) != 0 ? info.at(kInfoReason) : 5001;
        else if (!g_hosting && e != 3 && now - x->opened > 20000) why = 1;
        else if (!g_hosting && e == 3 && now - x->seen > 8000) why = 2;
        if (e == 3 && x->got > 0 && now - x->up_at > 6000 && now - x->seen < 3000) { x->tries = 0; x->reason = 0; }
        if (why != 0) {
            const std::string t = has ? text((const char*)info.raw + kInfoText) : "";
            log(which(x) + "caiu no estado " + std::to_string(e) + ", motivo " + std::to_string(why) + (x->relay ? ", so servidor" : ", com caminho direto") + ", enviados "
                + std::to_string(x->sent) + ", recebidos " + std::to_string(x->got) + (!t.empty() && t.size() < 100 ? ", " + no_addresses(t) : ""));
            const uint32_t c = x->con; set_con(x, 0);
            hang_up(c, why < 3 ? 1000 + why : 1000, "de novo");
            x->state = 0; x->reason = why; x->relay = !x->relay; x->tries++;
            x->next = now + (x->tries < 6 ? 1000 : 6000);
        }
    }
    if (!g_hosting && x->con == 0 && now >= x->next && in_room(x->id)) {
        ConfigValue o[3]; const int n = options(o, x->relay);
        x->opened = now; x->sent = 0; x->got = 0; x->state = 1;
        set_con(x, api.SteamAPI_ISteamNetworkingSockets_ConnectP2P(g_sockets, x->identity, kChannel, n, o));
        log(which(x) + "ligando, tentativa " + std::to_string(x->tries + 1) + (x->relay ? ", so servidor" : ", com caminho direto"));
        if (x->con == 0) { x->reason = 5002; x->tries++; x->relay = !x->relay; x->next = now + 5000; }
    }
    const Words w = { "ligacao", std::to_string(x->id), std::to_string(x->state), std::to_string(x->reason), std::to_string(x->tries + 1), x->got > 0 && now - x->seen < 3000 ? "1" : "0" };
    const std::string s = w[2] + " " + w[3] + " " + w[4] + " " + w[5];
    if (s != x->told) { x->told = s; say(w); }
}
void look_after_all(int64_t now) {
    // who knocked: only gets in if in my room. The news of the room may come after the connection, so it waits a little
    for (int i = (int)g_waiting.size() - 1; i >= 0; i--) {
        const Waiting w = g_waiting[i];
        if (g_hosting && in_room(w.id) && (find_link(w.id) || g_links.size() < (size_t)kGuests)) { g_waiting.erase(g_waiting.begin() + i); accept(w.con, w.id); }
        else if (now - w.at > 8000) { g_waiting.erase(g_waiting.begin() + i); hang_up(w.con, 1003, "fora da sala"); log("recusei quem nao esta na sala"); }
    }
    for (Link* x : g_links) look_after(x, now);
}

// ---------------------------------------------------------------- the room
// each one writes in the room which step it is at. So the log of one PC also tells what happens on the other, even without a connection
std::string g_my_step, g_exe = "-"; int64_t g_step_at = -10000;
void steps(int64_t now) {
    if (g_lobby == 0) { g_my_step.clear(); for (Link* y : g_links) y->step.clear(); return; }
    std::string m = std::string(kLobbyVersion) + (g_hosting ? " h" : " c") + " exe:" + g_exe;
    for (Link* y : g_links)
        m += " | e" + std::to_string(y->state) + " m" + std::to_string(y->reason) + " n" + std::to_string(y->tries + 1) + (y->relay ? " servidor" : " direto")
            + " env" + (y->sent > 0 ? "1" : "0") + " rec" + (y->got > 0 && now - y->seen < 3000 ? "1" : "0");
    if (m != g_my_step && now - g_step_at >= 1000) { g_step_at = now; g_my_step = m; api.SteamAPI_ISteamMatchmaking_SetLobbyMemberData(g_lobbies, g_lobby, "p", m.c_str()); }
    for (Link* y : g_links) {
        const std::string d = text(api.SteamAPI_ISteamMatchmaking_GetLobbyMemberData(g_lobbies, g_lobby, y->id, "p"));
        if (d != y->step && d.size() < 300) { y->step = d; if (!d.empty()) say({ "dele", std::to_string(y->id), d }); }
    }
}
void close_all() {
    drop_all();
    for (const Waiting& w : g_waiting) hang_up(w.con, 1000, "fechou");
    g_waiting.clear();
    listen(false);
    if (g_lobby != 0) api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, g_lobby);
    g_lobby = g_owner = g_entering = g_back_to = 0; g_hosting = g_creating = false; g_to_invite.clear();
}
bool enter(uint64_t l) {
    if (l == 0 || l == g_lobby || l == g_entering) return false;
    const uint64_t o = g_owner;
    close_all(); // one only enters a room by leaving the other
    g_owner = o; g_entering = l; g_entering_at = now_ms();
    api.SteamAPI_ISteamMatchmaking_JoinLobby(g_lobbies, l);
    return true;
}
// the player chose this room (the other entries are the automatic return to the same host)
void take(uint64_t l) { const uint64_t o = g_owner; g_owner = 0; if (enter(l)) say({ "entrando" }); else g_owner = o; }
void send_invites() {
    if (g_lobby == 0 || !g_hosting) return;
    for (uint64_t id : g_to_invite) say({ api.SteamAPI_ISteamMatchmaking_InviteUserToLobby(g_lobbies, g_lobby, id) ? "enviado" : "naoenviado", std::to_string(id) });
    g_to_invite.clear();
}
uint64_t number(const std::string& s) { uint64_t v = 0; for (char c : s) { if (c < '0' || c > '9') return 0; v = v * 10 + (c - '0'); } return v; }
void obey(const Words& p) {
    const uint64_t id = p.size() > 1 ? number(p[1]) : 0;
    if (p[0] == "exe") { g_exe = p.size() > 1 ? p[1] : "-"; return; }
    log("pedido: " + p[0]);
    if (p[0] == "hospedar" || p[0] == "convidar") {
        if (!g_hosting) { close_all(); g_hosting = true; g_creating_at = -100000; listen(true); }
        if (p[0] == "convidar" && id != 0 && std::find(g_to_invite.begin(), g_to_invite.end(), id) == g_to_invite.end()) g_to_invite.push_back(id);
        send_invites();
    }
    else if (p[0] == "entrar") take(id);
    else if (p[0] == "fechar") close_all();
}
uint64_t host_of(uint64_t l) {
    const std::string s = text(api.SteamAPI_ISteamMatchmaking_GetLobbyData(g_lobbies, l, kHostKey));
    return s.empty() ? api.SteamAPI_ISteamMatchmaking_GetLobbyOwner(g_lobbies, l) : number(s);
}
uint64_t room_of(uint64_t id) {
    GamePlayed j{};
    return api.SteamAPI_ISteamFriends_GetFriendGamePlayed(g_friends, id, &j) && (j.game & 0xFFFFFF) == kGame ? j.lobby : 0;
}
// the room of the host I look for. Who was invited by another guest may not be the host's friend: finds the room through a friend who is in it
uint64_t host_room() {
    if (const uint64_t l = room_of(g_owner)) return l;
    const int n = api.SteamAPI_ISteamFriends_GetFriendCount(g_friends, 4);
    for (int i = 0; i < n; i++) {
        const uint64_t l = room_of(api.SteamAPI_ISteamFriends_GetFriendByIndex(g_friends, i, 4));
        if (l == 0) continue;
        if (text(api.SteamAPI_ISteamMatchmaking_GetLobbyData(g_lobbies, l, kHostKey)) == std::to_string(g_owner)) return l;
        api.SteamAPI_ISteamMatchmaking_RequestLobbyData(g_lobbies, l); // comes soon; used in the next search
    }
    return 0;
}
// some events come twice, so dealing with one again must change nothing
void deal(const Event& e) {
    const Bytes& d = e.data;
    if (e.what == kLobbyCreated) { // result, lobby (8)
        if (!g_creating) return;
        g_creating = false;
        const uint64_t l = peek<int32_t>(d, 0) != 1 ? 0 : peek<uint64_t>(d, 8);
        if (l == 0) { say({ "falhou", "criar" }); return; }
        if (!g_hosting) { api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, l); return; }
        g_lobby = l;
        api.SteamAPI_ISteamMatchmaking_SetLobbyData(g_lobbies, l, kLobbyKey, kLobbyVersion);
        api.SteamAPI_ISteamMatchmaking_SetLobbyData(g_lobbies, l, kHostKey, std::to_string(g_my_id).c_str());
        say({ "sala" });
        send_invites();
    } else if (e.what == kLobbyEnter) { // lobby, permissions (8), locked (12), answer (16)
        const uint64_t l = peek<uint64_t>(d, 0); const int r = peek<int32_t>(d, 16);
        if (g_entering == 0) {
            // I got into a room the player had already let go of: leave, or the other waits for someone who is not coming
            if (r == 1 && l != g_lobby && !g_creating && !g_hosting) api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, l);
            return;
        }
        if (l != g_entering) return;
        g_entering = 0;
        if (g_hosting) { // going back to my own room
            if (r != 1 || host_of(l) != g_my_id) { if (r == 1) api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, l); g_creating_at = -100000; return; } // no longer possible: opens another
            g_lobby = l; log("voltei para a sala"); say({ "sala" });
            const int n = api.SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(g_lobbies, l); // who came in while I was out
            for (int i = 0; i < n; i++) { const uint64_t m = api.SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(g_lobbies, l, i); if (m != 0 && m != g_my_id) add_link(m); }
            send_invites();
            return;
        }
        if (r != 1) { say({ "falhou", r == 4 ? "cheia" : r == 2 ? "sumiu" : "entrar" }); return; }
        const uint64_t owner = host_of(l);
        const std::string version = text(api.SteamAPI_ISteamMatchmaking_GetLobbyData(g_lobbies, l, kLobbyKey));
        if (owner == g_my_id || owner == 0 || version != kLobbyVersion) {
            api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, l); if (owner != 0) g_owner = 0; // the host has just left: keep looking for the new room
            say({ "falhou", version == kLobbyVersion ? "sumiu" : version.compare(0, 2, "2p") == 0 ? "outra2p" : "outra" });
            return;
        }
        g_lobby = l; g_owner = owner;
        add_link(g_owner);
    } else if (e.what == kLobbyChat) { // lobby, who changed (8), by whom (16), what (24)
        const uint64_t id = peek<uint64_t>(d, 8);
        if (!g_hosting || peek<uint64_t>(d, 0) != g_lobby || id == g_my_id || peek<int32_t>(d, 24) != 1) return;
        add_link(id);
    } else if (e.what == kInvite) { // who, lobby (8), game (16)
        if ((peek<uint64_t>(d, 16) & 0xFFFFFF) == kGame) say({ "convite", std::to_string(peek<uint64_t>(d, 8)), name_of(peek<uint64_t>(d, 0)) });
    } else if (e.what == kJoinRequested) { // the player accepted the invite in Steam
        take(peek<uint64_t>(d, 0));
    } else if (e.what == kConnection) { // connection, its info (8), old state
        const uint32_t con = peek<uint32_t>(d, 0), from = peek<uint32_t>(d, 8 + kInfoListen);
        if (peek<int32_t>(d, 8 + kInfoState) != 1 || from == 0 || from != g_listen) return; // only who is arriving at the mod's own door
        const uint64_t id = peek<int32_t>(d, 8) == 16 ? peek<uint64_t>(d, 16) : 0;
        for (int i = (int)g_waiting.size() - 1; i >= 0; i--) {
            if (g_waiting[i].con == con) return;
            if (g_waiting[i].id == id) { hang_up(g_waiting[i].con, 1000, "trocou"); g_waiting.erase(g_waiting.begin() + i); }
        }
        if (g_waiting.size() >= 8) { hang_up(con, 1000, "cheio"); return; }
        g_waiting.push_back({ con, id, now_ms() }); // settled in look_after_all
    }
}

// what settles itself: a room that fell, a partner who left, the host's game opened again
void check(int64_t now) {
    if (g_lobby != 0 && api.SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(g_lobbies, g_lobby) == 0) { if (g_hosting) g_back_to = g_lobby; g_lobby = 0; log("a sala caiu"); }
    if (g_entering != 0 && now - g_entering_at > 20000) { g_entering = 0; if (g_hosting) g_creating_at = -100000; else say({ "falhou", "entrar" }); }
    if (g_creating && now - g_creating_at > 20000) { g_creating = false; say({ "falhou", "criar" }); }
    const bool off = !api.SteamAPI_ISteamUser_BLoggedOn(g_user);
    if (off != g_no_network) { g_no_network = off; say({ "offline", off ? "1" : "0" }); }
    if (g_hosting && g_lobby == 0 && g_entering == 0 && !g_creating && now - g_creating_at > 5000 && api.SteamAPI_ISteamUser_BLoggedOn(g_user)) {
        g_creating_at = now;
        if (g_back_to != 0) { g_entering = g_back_to; g_back_to = 0; g_entering_at = now; api.SteamAPI_ISteamMatchmaking_JoinLobby(g_lobbies, g_entering); return; }
        g_creating = true;
        api.SteamAPI_ISteamMatchmaking_CreateLobby(g_lobbies, 1, kGuests + 1); // 1 = friends only
    }
    // out of the room but with data arriving, the game goes on (Steam maintenance drops the room, not the connection)
    for (int i = (int)g_links.size() - 1; i >= 0; i--) {
        Link* x = g_links[i];
        const std::string name = name_of(x->id); if (name != x->name) { x->name = name; say({ "nome", std::to_string(x->id), name }); }
        if (now - std::max(x->seen, x->joined) <= 10000 || in_room(x->id)) continue;
        say({ "saiu", std::to_string(x->id), g_hosting && !x->tried && x->step.empty() ? "1" : "0" });
        drop(x);
        if (!g_hosting && g_lobby != 0) { api.SteamAPI_ISteamMatchmaking_SetLobbyData(g_lobbies, g_lobby, kHostKey, "0"); api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, g_lobby); g_lobby = 0; }
    }
    // the game goes on but the Steam room changed (maintenance): moves to the host's one without dropping the connection, so invites from here work again
    if (g_owner != 0 && !g_hosting && !g_links.empty() && g_entering == 0 && now - g_searched_at > 3000 && (g_lobby == 0 || !in_room(g_owner))) {
        g_searched_at = now;
        const uint64_t l = host_room();
        if (l != 0 && l != g_lobby) {
            if (g_lobby != 0) api.SteamAPI_ISteamMatchmaking_LeaveLobby(g_lobbies, g_lobby);
            g_lobby = 0; g_entering = l; g_entering_at = now; log("mudando de sala");
            api.SteamAPI_ISteamMatchmaking_JoinLobby(g_lobbies, l);
        }
    }
    if (g_owner != 0 && !g_hosting && g_lobby == 0 && g_entering == 0 && g_links.empty() && now - g_searched_at > 3000) {
        g_searched_at = now;
        if (const uint64_t l = host_room()) enter(l);
    }
}
// friends online: 3 = with a room open in RE4, 2 = in RE4, 1 = online
std::string friend_list() {
    std::vector<std::pair<std::wstring, std::string>> l;
    const int n = api.SteamAPI_ISteamFriends_GetFriendCount(g_friends, 4);
    for (int i = 0; i < n; i++) {
        const uint64_t id = api.SteamAPI_ISteamFriends_GetFriendByIndex(g_friends, i, 4);
        const int e = api.SteamAPI_ISteamFriends_GetFriendPersonaState(g_friends, id);
        if (id == 0 || e == 0 || e == 7) continue;
        GamePlayed j{}; uint64_t room = 0; int k = 1;
        if (api.SteamAPI_ISteamFriends_GetFriendGamePlayed(g_friends, id, &j) && (j.game & 0xFFFFFF) == kGame) { room = j.lobby; k = room ? 3 : 2; }
        const std::string name = name_of(id);
        if (!g_photo.count(id) && g_photo.size() < 80) { g_photo[id] = 0; g_want_photo.push_back(id); }
        std::wstring key = std::to_wstring(9 - k) + wide(name);
        CharLowerBuffW(&key[0], (DWORD)key.size());
        l.push_back({ key, "{\"i\":\"" + std::to_string(id) + "\",\"n\":\"" + json_escape(name) + "\",\"s\":" + std::to_string(k) + ",\"l\":\"" + (room ? std::to_string(room) : "") + "\"}" });
    }
    std::sort(l.begin(), l.end());
    std::string s = "[";
    for (size_t i = 0; i < l.size() && i < 200; i++) s += (i ? "," : "") + l[i].second;
    return s + "]";
}
std::string place(uint32_t p) { // short name of a Valve server: gru, eze, scl...
    std::string s;
    for (char c : { (char)(p >> 16), (char)(p >> 8), (char)p, (char)(p >> 24) }) if (c) s += c;
    for (char c : s) if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'))) return "?";
    return s.size() >= 3 ? s : "?";
}
bool closest() { // the Steam server closest to this PC, from what Steam itself measured. true = there is a measurement
    std::vector<uint32_t> l(std::max(1, api.SteamAPI_ISteamNetworkingUtils_GetPOPCount(g_netutils)));
    const int n = api.SteamAPI_ISteamNetworkingUtils_GetPOPList(g_netutils, l.data(), (int)l.size());
    int best = INT_MAX; uint32_t which_one = 0;
    for (int i = 0; i < n && i < (int)l.size(); i++) { const int ms = api.SteamAPI_ISteamNetworkingUtils_GetDirectPingToPOP(g_netutils, l[i]); if (ms >= 0 && ms < best) { best = ms; which_one = l[i]; } }
    if (which_one) say({ "perto", place(which_one), std::to_string(best) });
    return which_one != 0;
}
void route(Link* x) { // which way the conversation goes: direct between the PCs or through a Valve server, and the ping Steam measures
    static ConnectionInfo info; static int32_t quick[64];
    if (x->con == 0 || !api.SteamAPI_ISteamNetworkingSockets_GetConnectionInfo(g_sockets, x->con, &info) || info.at(kInfoState) != 3) return;
    if (api.SteamAPI_ISteamNetworkingSockets_GetConnectionRealTimeStatus(g_sockets, x->con, quick, 0, nullptr) != 1) return;
    const uint32_t relay = (uint32_t)info.at(kInfoRelayPop), theirs = (uint32_t)info.at(kInfoTheirPop);
    say({ "rota", std::to_string(x->id), relay ? place(relay) : "direta", theirs ? place(theirs) : "-", std::to_string(quick[1]) });
}

void steam_loop() {
    while (g_api_state == kNothing) Sleep(250);
    if (g_api_state != kReady) { say({ "erro", "dll" }); return; }
    g_user = api.SteamAPI_SteamUser_v021(); g_friends = api.SteamAPI_SteamFriends_v017(); g_lobbies = api.SteamAPI_SteamMatchmaking_v009();
    g_utils = api.SteamAPI_SteamUtils_v010(); g_netutils = api.SteamAPI_SteamNetworkingUtils_SteamAPI_v004(); g_sockets = api.SteamAPI_SteamNetworkingSockets_SteamAPI_v012();
    if (!g_user || !g_friends || !g_lobbies || !g_utils || !g_netutils || !g_sockets) { say({ "erro", "dll" }); return; }
    api.SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(g_netutils);
    g_my_id = api.SteamAPI_ISteamUser_GetSteamID(g_user);
    say({ "pronto", text(api.SteamAPI_ISteamFriends_GetPersonaName(g_friends)) });

    int64_t events_at = -1000, cared_at = 0, checked_at = -10000, listed_at = -10000, counted_at = 0, routed_at = -10000, photo_at = 0;
    std::string list; int network = -9999; bool close = false;
    for (;;) {
        const int64_t now = now_ms();
        receive_packets();
        if (now - events_at >= 30) {
            events_at = now;
            std::deque<Event> events; { Guard g(g_events_lock); events.swap(g_events); }
            for (const Event& e : events) deal(e);
            std::deque<Words> orders; { Guard g(g_queue_lock); orders.swap(g_orders); }
            for (const Words& w : orders) { obey(w); checked_at = -10000; }
        }
        if (now - cared_at >= 100) { cared_at = now; look_after_all(now); }
        if (now - checked_at >= 1000) { checked_at = now; check(now); steps(now); }
        // during a game the list of friends only matters to a host with seats left, and every 10 s: it would delay the packets
        const size_t q = g_links.size();
        if (now - listed_at >= 3000 && (q == 0 || (g_hosting && q < (size_t)kGuests && now - listed_at >= 10000))) {
            listed_at = now;
            std::string l = friend_list();
            if (l != list) { list = l; say({ "amigos", l }); }
        }
        if (q == 0 && now - photo_at >= 250) { photo_at = now; one_photo(); }
        if (now - counted_at >= 5000) {
            counted_at = now;
            const int e = api.SteamAPI_ISteamNetworkingUtils_GetRelayNetworkStatus(g_netutils, nullptr); // 100 = ready
            if (e != network) { network = e; say({ "rede", std::to_string(e) }); }
            if (!close && q == 0 && e == 100) close = closest();
        }
        if (q > 0 && now - routed_at >= 5000) { routed_at = now; for (Link* x : g_links) route(x); }
        Sleep(q > 0 ? 1 : 15);
    }
}

// ---------------------------------------------------------------- the bridge's side: what the menu sees and asks
struct Person { std::string id, name, route, noted; uint16_t number = 0; int state = 0, reason = 0, tries = 1, their_reason = 0, their_tries = 1; bool arriving = false; int64_t route_at = -100000; };
std::vector<Person> g_people;                       // who is in the room with me: the guests, or the host
std::string g_role;                                 // h = I host, c = guest
std::string g_state = "espera", g_why, g_me, g_friend_list = "[]", g_fail, g_invite_from, g_invite_room, g_last, g_close, g_written, g_asked_room, g_exe_told, g_state_note;
bool g_room_open = false, g_joining = false, g_offline = false;
std::string g_fail_of;                              // name of who came in and left without connecting
int g_relay_network = 100;                          // 100 = ready; less = Steam has not reached its servers yet
int64_t g_alone_since = -1;                // guest: since when nobody hosts the room I was in; -1 = not alone
int g_why_not = 0;                        // 1 = the host left, 2 = many attempts and nothing
std::string g_photos; int g_photo_n = 0, g_photo_written = 0; int64_t g_photo_at = 0, g_waiting_since = -1;

Person* person(const std::string& id) { for (Person& p : g_people) if (p.id == id) return &p; return nullptr; }
std::string nth(const Person* p) { return std::to_string(p - g_people.data() + 1); }
void clear() { g_people.clear(); g_role.clear(); g_room_open = g_joining = false; }
std::string city(const std::string& c) {
    static const char* const names[][2] = {
        {"gru","Sao Paulo"},{"eze","Buenos Aires"},{"scl","Santiago"},{"lim","Lima"},{"bog","Bogota"},{"iad","Virginia"},{"atl","Atlanta"},{"ord","Chicago"},
        {"dfw","Dallas"},{"lax","Los Angeles"},{"sea","Seattle"},{"mia","Miami"},{"mad","Madrid"},{"par","Paris"},{"lhr","London"},{"fra","Frankfurt"},
        {"ams","Amsterdam"},{"sto","Stockholm"},{"waw","Warsaw"},{"vie","Vienna"},{"hel","Helsinki"} };
    for (auto& n : names) if (c.compare(0, 3, n[0]) == 0) return n[1];
    std::string u = c; for (char& x : u) if (x >= 'a' && x <= 'z') x -= 32;
    return u;
}
std::string launch_room() { // invite accepted with the game closed: Steam opens the game with +connect_lobby <number>
    const std::string c = utf8(GetCommandLineW());
    size_t i = c.find("+connect_lobby");
    if (i == std::string::npos) return "";
    i += 14;
    while (i < c.size() && (c[i] == ' ' || c[i] == '"')) i++;
    std::string n; while (i < c.size() && c[i] >= '0' && c[i] <= '9' && n.size() < 20) n += c[i++];
    return n;
}
std::string start_hosting() {
    clear(); g_role = "h";
    net::host(); // already hosting by IP, the same session goes on
    return "hospedar";
}
std::string hear(const Words& w, int64_t now) {
    const std::string& k = w[0];
    Person* p = w.size() > 1 ? person(w[1]) : nullptr;
    if (k == "pronto") {
        g_state = "pronto"; g_why.clear(); g_me = w[1]; g_exe_told.clear();
        note("Steam pronta");
        if (!g_asked_room.empty()) order({ "entrar", g_asked_room });
        g_asked_room.clear();
    } else if (k == "erro") { g_state = "erro"; g_why = w[1]; note("Steam: erro " + w[1]); }
    else if (k == "sala") { g_room_open = true; if (g_fail == "criar") g_fail.clear(); note("Steam: sala aberta"); }
    else if (k == "entrando") {
        const bool had = !g_role.empty();
        clear(); g_joining = true; g_fail.clear(); g_invite_room.clear();
        if (!had) return "";
        net::leave();
        return "parado";
    } else if (k == "parceiro") {
        g_joining = false; g_fail.clear(); g_invite_room.clear();
        if (w[1] == "c") g_people.clear();
        g_people.erase(std::remove_if(g_people.begin(), g_people.end(), [&](const Person& y) { return y.id == w[2]; }), g_people.end());
        Person n; n.id = w[2]; n.number = (uint16_t)number(w[3]); n.name = w[4]; g_people.push_back(n);
        note("Steam: parceiro na sala, " + std::to_string(g_people.size()));
        if (w[1] != "c") return ""; // when hosting, net.cpp recognises each one by the usual handshake
        g_role = "c"; g_room_open = false;
        net::join(net::steam_endpoint(n.number));
        return "entrar";
    } else if (k == "saiu") {
        if (g_role == "c") g_alone_since = now - 10000;
        if (p && w[2] == "1") { g_fail = "bateu"; g_fail_of = p->name; }
        if (p) g_people.erase(g_people.begin() + (p - g_people.data()));
        note("Steam: alguem saiu da sala, ficaram " + std::to_string(g_people.size()));
    } else if (k == "falhou") {
        if (g_joining || g_role == "h") g_fail = w[1]; // the automatic return tries again without a warning
        g_joining = false; note("Steam: falhou " + w[1]);
    } else if (k == "nome") { if (p) p->name = w[2]; }
    else if (k == "convite") { g_invite_room = w[1]; g_invite_from = w[2]; }
    else if (k == "enviado") { g_last = w[1] + ":ok"; note("Steam: convite enviado"); }
    else if (k == "naoenviado") { g_last = w[1] + ":nao"; note("Steam: convite nao saiu"); }
    else if (k == "amigos") g_friend_list = w[1];
    else if (k == "perto") { g_close = city(w[1]) + " (" + w[2] + " ms)"; note("Steam: servidor mais perto " + w[1] + ", " + w[2] + " ms"); }
    else if (k == "rota" && p) {
        p->route = w[2];
        if (w[2] != p->noted) { p->noted = w[2]; p->route_at = -100000; }
        if (now - p->route_at >= 60000) { p->route_at = now; note("Steam: rota " + nth(p) + " " + w[2] + ", servidor dele " + w[3] + ", " + w[4] + " ms"); }
    } else if (k == "ligacao" && p) {
        p->state = atoi(w[2].c_str()); p->reason = atoi(w[3].c_str()); p->tries = atoi(w[4].c_str()); p->arriving = w[5] == "1";
        note("Steam: ligacao " + nth(p) + " " + w[2] + " " + w[3] + " " + w[4] + " " + w[5]);
    } else if (k == "dele" && p) {
        // the guest has a single connection: the reason it sees is shown to the host too
        p->their_reason = 0; p->their_tries = 1;
        const size_t i = w[2].find(" | e");
        int e, m, n;
        if (g_role == "h" && i != std::string::npos && sscanf(w[2].c_str() + i, " | e%d m%d n%d", &e, &m, &n) == 3 && m >= 0 && m < 100000 && n > 0 && n < 100000) { p->their_reason = m; p->their_tries = n; }
        note("Steam: ele " + nth(p) + ": " + w[2]);
    } else if (k == "offline") { g_offline = w[1] == "1"; note(std::string("Steam: ") + (g_offline ? "sem rede" : "com rede")); }
    else if (k == "foto") { g_photos += (g_photo_n++ ? "," : "") + std::string("\"") + w[1] + "\":\"" + w[2] + "\""; }
    else if (k == "rede") { g_relay_network = atoi(w[1].c_str()); note("Steam: rede " + w[1]); }
    else if (k == "log") note("Steam: log " + w[1]);
    return "";
}
void write_state() {
    std::string ps;
    for (const Person& g : g_people)
        ps += (ps.empty() ? "" : ",") + std::string("{\"n\":\"") + json_escape(g.name) + "\",\"cx\":" + std::to_string(g.state) + ",\"mt\":" + std::to_string(g.reason != 0 || g.arriving ? g.reason : g.their_reason) + ",\"tn\":" + std::to_string(std::max(g.tries, g.arriving ? 1 : g.their_tries))
            + ",\"rx\":" + (g.arriving ? "true" : "false") + ",\"rota\":\"" + (g.route.empty() || g.route == "direta" ? g.route : city(g.route)) + "\"}";
    const std::string j = "{\"e\":\"" + g_state + "\",\"m\":\"" + g_why + "\",\"eu\":\"" + json_escape(g_me) + "\",\"papel\":\"" + g_role + "\",\"sala\":" + (g_room_open ? "true" : "false")
        + ",\"entrando\":" + (g_joining ? "true" : "false") + ",\"ps\":[" + ps + "],\"f\":\"" + g_fail + "\",\"fn\":\"" + json_escape(g_fail_of) + "\",\"off\":" + (g_offline ? "true" : "false")
        + ",\"rd\":" + std::to_string(g_relay_network) + ",\"pq\":\"" + why_not() + "\",\"cs\":\"" + g_invite_room + "\",\"cn\":\"" + json_escape(g_invite_from)
        + "\",\"perto\":\"" + g_close + "\",\"nf\":" + std::to_string(g_photo_written) + ",\"u\":\"" + g_last + "\",\"am\":" + g_friend_list + "}";
    if (j == g_written) return;
    g_written = j;
    write_later(data_file("steam.json"), to_bytes(j));
}
bool word(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'; }
} // namespace

void start(const REFrameworkPluginInitializeParam* ref) {
    g_asked_room = launch_room();
    if (ref && ref->functions && ref->functions->on_pre_application_entry) ref->functions->on_pre_application_entry("UpdateBehavior", on_game_frame);
    start_thread(steam_loop, THREAD_PRIORITY_ABOVE_NORMAL);
}
void send(uint16_t number, const uint8_t* p, size_t n) {
    Guard g(g_links_lock);
    for (Link* x : g_links)
        if (x->number == number) {
            if (x->con != 0 && api.SteamAPI_ISteamNetworkingSockets_SendMessageToConnection(g_sockets, x->con, p, (uint32_t)n, kSendNow, nullptr) == 1) InterlockedIncrement(&x->sent);
            return;
        }
}
std::string step(bool scripts_running) {
    const int64_t now = now_ms();
    std::string mode;
    if (g_state == "espera" && scripts_running) { // the game is running but its Steam never started
        if (g_waiting_since < 0) g_waiting_since = now;
        if (now - g_waiting_since > 60000) { g_state = "erro"; g_why = "init"; note("Steam: erro init"); }
    }
    const std::wstring f = data_file("steam_pedido.json");
    Bytes b;
    if (file_exists(f) && read_file(f, b)) {
        std::string a, id;
        if (DeleteFileW(f.c_str())) { const std::string s = to_string(b); a = json_text(s, "a", word); id = json_text(s, "id", word); }
        for (char c : id) if (c < '0' || c > '9') a.clear();
        if (id.size() > 20) a.clear();
        if (!a.empty()) g_fail.clear();
        if (a == "recusar") g_invite_room.clear();
        else if (g_state == "pronto" && (a == "hospedar" || a == "convidar")) {
            if (g_role != "h") mode = start_hosting();
            if (a == "convidar") order({ a, id }); else order({ a });
        }
        else if (g_state == "pronto" && a == "entrar" && !id.empty()) { g_invite_room.clear(); order({ "entrar", id }); }
    }
    std::deque<Words> news; { Guard g(g_queue_lock); news.swap(g_news); }
    for (const Words& w : news) { const std::string m = hear(w, now); if (!m.empty()) mode = m; }
    if (g_state == "pronto") {
        if (g_state_note != g_exe_told) { g_exe_told = g_state_note; order({ "exe", g_state_note }); }
        // the guest has to be sending to the Steam partner. If something changed the destination, fix it and write it down
        if (g_role == "c" && !g_people.empty() && mode.empty() && (net::hosting() || !net::goes_to(net::steam_endpoint(g_people[0].number)))) {
            net::join(net::steam_endpoint(g_people[0].number));
            note("Steam: destino consertado"); mode = "entrar";
        }
        // the Steam room is open and the session stopped: nobody could get in
        if (g_role == "h" && mode.empty() && !net::hosting()) { net::host(); note("Steam: voltou a hospedar"); mode = "hospedar"; }
    }
    if (g_role != "c" || !g_people.empty() || g_state != "pronto") g_alone_since = -1; else if (g_alone_since == -1) g_alone_since = now;
    g_why_not = g_role != "c" || g_state != "pronto" ? 0 : g_people.empty() ? (g_alone_since != -1 && now - g_alone_since > 6000 ? 1 : 0) : g_people[0].tries >= 4 && !g_people[0].arriving ? 2 : 0;
    if (g_photo_n != g_photo_written && now - g_photo_at > 1000) {
        g_photo_at = now; g_photo_written = g_photo_n;
        write_later(data_file("steam_fotos.json"), to_bytes("{" + g_photos + "}"));
    }
    write_state();
    return mode;
}
void stop() {
    if (g_role.empty() && !g_joining) return;
    order({ "fechar" });
    clear();
}
bool active() { return !g_role.empty(); }
const char* why_not() { return g_why_not == 1 ? "saiu" : g_why_not == 2 ? "falhou" : ""; }
bool someone_in_room() { return !g_role.empty() && !g_people.empty(); }
void set_note(const std::string& s) { g_state_note = s; }
} // namespace steam
