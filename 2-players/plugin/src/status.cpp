#include "status.h"
#include "channel.h"
#include "net.h"
#include "steam.h"
#include <iphlpapi.h>
#include <icmpapi.h>

namespace status {
namespace {
Mutex g_lock;
std::string g_game = "abrindo", g_link = "parado", g_hint, g_error, g_ips;
bool g_reopen = false;
bool g_sign = false;           // the scripts already gave a sign of life
int g_scripts_version = 0;
int64_t g_started = 0;
int g_icmp = -1;               // -1 unknown, 0 silent, 1 answered
uint32_t g_icmp_of = 0;

std::string read_ips() {
    std::string radmin, others;
    ULONG n = 32768; Bytes b;
    for (int i = 0; i < 3; i++) {
        b.resize(n);
        const ULONG r = GetAdaptersAddresses(AF_INET, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER, nullptr, (IP_ADAPTER_ADDRESSES*)b.data(), &n);
        if (r == ERROR_BUFFER_OVERFLOW) continue;
        if (r != NO_ERROR) return "";
        for (auto* a = (IP_ADAPTER_ADDRESSES*)b.data(); a; a = a->Next) {
            if (a->OperStatus != IfOperStatusUp) continue;
            for (auto* u = a->FirstUnicastAddress; u; u = u->Next) {
                const uint32_t ip = ((sockaddr_in*)u->Address.lpSockaddr)->sin_addr.s_addr;
                if ((ip & 255) == 127) continue;
                std::string& to = (ip & 255) == 26 ? radmin : others;
                to += (to.empty() ? "" : ", ") + net::ip_text(ip);
            }
        }
        break;
    }
    return radmin + (radmin.empty() || others.empty() ? "" : ", ") + others;
}
int64_t age(const std::wstring& f) { // ms since the file was written
    int64_t t;
    return file_info(f, &t, nullptr) ? (utc_100ns() - t) / 10000 : INT64_MAX;
}
// is the PC of the typed address on the network? Only when nobody answered at the co-op port
void icmp_loop() {
    HANDLE h = IcmpCreateFile();
    if (h == INVALID_HANDLE_VALUE) return;
    for (;; Sleep(5000)) {
        const uint32_t ip = net::partner_ip();
        if (ip == 0 || net::hosting() || net::linked() || steam::active()) { Guard g(g_lock); g_icmp = -1; continue; }
        { Guard g(g_lock); if (ip != g_icmp_of) { g_icmp_of = ip; g_icmp = -1; } }
        uint8_t reply[256]; char data[8] = {};
        const DWORD n = IcmpSendEcho(h, ip, data, sizeof data, nullptr, reply, sizeof reply, 1500);
        const int ok = n > 0 && ((ICMP_ECHO_REPLY*)reply)->Status == IP_SUCCESS ? 1 : 0;
        Guard g(g_lock); g_icmp = ok;
    }
}
void look_loop() { for (;; Sleep(1000)) look(); }
bool home(uint32_t ip) { const int a = ip & 255, b = ip >> 8 & 255; return a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31); }
bool any(char) { return true; }
bool own_ip(uint32_t ip) { Guard g(g_lock); return ip != 0 && (", " + g_ips + ",").find(", " + net::ip_text(ip) + ",") != std::string::npos; }
} // namespace

void must_reopen() { Guard g(g_lock); g_reopen = true; g_game = "reabrir"; }
bool reopen() { Guard g(g_lock); return g_reopen; }
void start() {
    g_started = now_ms();
    look();
    start_thread(look_loop);
    start_thread(icmp_loop);
}
void look() {
    static int64_t ips_at = -10000;
    const int64_t now = now_ms();
    if (now - ips_at > 5000) { ips_at = now; const std::string n = read_ips(); Guard g(g_lock); if (!n.empty()) g_ips = n; } // Radmin may be turned on later
    const bool playing = channel::packet_age() < 3000 || age(data_file("local.json")) < 3000;
    // the scripts say they are alive every 2 s, also on the title screen: {"n":3,"v":4011,"e":""}
    std::string j;
    bool have = channel::alive(j);
    if (!have && age(data_file("vivo.json")) < 8000) { Bytes b; if (read_file(data_file("vivo.json"), b)) { j = to_string(b); have = true; } }
    int v;
    Guard g(g_lock);
    if (g_reopen) { g_game = "reabrir"; return; }
    if (have && json_int(j, "v", &v)) { g_sign = true; g_scripts_version = v; g_error = json_text(j, "e", any); }
    if (g_sign) {
        if (g_scripts_version != kModVersion) g_game = "reabrir";
        else if (playing) g_game = "jogando";
        else g_game = g_error.empty() ? "menu" : "erro";
    } else g_game = now - g_started < 90000 ? "abrindo" : "script";
}
void work_out(const std::string& mode) {
    std::string l, h;
    if (mode == "parado") l = "parado";
    else if (net::linked()) {
        const int s = net::their_signals();
        if (own_ip(net::partner_ip())) l = "seu_ip";
        else if (net::receiving()) l = "ok";
        else if (s == -2) l = "ligando";
        else if (s < 0) l = "pc";
        else if (!(s & net::kOpen)) l = "fechado_dele";
        else if (!(s & net::kMod)) l = "mod_dele";
        else l = s & net::kPlaying ? "chegando" : "menu_dele";
    }
    else if (net::hosting() || !net::has_partner()) {
        l = "esperando";
        h = steam::someone_in_room() ? "ligando" : net::has_partner() ? "saiu" : steam::active() ? "steam" : "";
    }
    else if (steam::active()) { l = "sem_resposta"; h = *steam::why_not() ? std::string("steam_") + steam::why_not() : "steam"; }
    else {
        const uint32_t ip = net::partner_ip();
        const int64_t w = net::waiting_ms();
        const bool own = own_ip(ip);
        Guard g(g_lock);
        l = "sem_resposta";
        if (own) l = "seu_ip";
        else if (w < 4000) h = "";
        else if (g_icmp == 1 && g_icmp_of == ip) h = "responde";
        else if ((ip & 255) == 26 && (", " + g_ips).find(", 26.") == std::string::npos) h = "radmin";
        else if (home(ip)) h = "casa";
        else if (g_icmp == 0 && g_icmp_of == ip) h = "mudo";
    }
    Guard g(g_lock); g_link = l; g_hint = h;
}
void log_changes(const std::string& mode) { // only what lasts 2 s, and never an IP
    static std::string seen, told; static int64_t at = 0;
    std::string s;
    {
        Guard g(g_lock);
        s = mode + " | " + g_game + (g_error.empty() ? "" : " (" + g_error + ")") + " | " + g_link + (g_hint.empty() ? "" : " (" + g_hint + ")");
    }
    s += " | v" + std::to_string(kModVersion) + " / v" + std::to_string(net::their_version()) + " (dll)" + (net::in_pieces() ? " | em pedacos" : "");
    // the connection can fail in one direction only: the partner says whether my data arrives
    if (net::receiving() && net::their_signals() >= 0) s += net::their_signals() & net::kReceiving ? " | ele recebe" : " | ele nao recebe";
    const int64_t now = now_ms();
    if (s != seen) { seen = s; at = now; }
    if (s == told || now - at < 2000) return;
    told = s; note(s);
}
std::string my_game() { Guard g(g_lock); return g_game; }
std::string link() { Guard g(g_lock); return g_link; }
std::string my_ips() { Guard g(g_lock); return g_ips; }
int signals() {
    const std::string m = my_game();
    return net::kOpen | (m == "menu" || m == "jogando" || m == "erro" || m == "abrindo" ? net::kMod : 0) | (m == "jogando" ? net::kPlaying : 0);
}
std::string fields() {
    Guard g(g_lock);
    return ",\"m\":\"" + g_game + "\",\"d\":\"" + g_link + "\",\"h\":\"" + g_hint + "\",\"via\":\"" + (steam::active() ? "steam" : "ip") + "\",\"vd\":" + std::to_string(net::their_version());
}
} // namespace status
