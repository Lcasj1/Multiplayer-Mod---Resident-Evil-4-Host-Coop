// RE4 Coop 4P - online co-op for up to 4 players in Resident Evil 4 (2023). By Kovacs.
//
// This plugin is the network half of the mod. The co-op itself (partners, enemies, items, menu) is in the Lua scripts in
// reframework\autorun. The plugin takes the data of this player from the scripts, sends it to the other players in the session and
// hands theirs back. It connects by IP (UDP port 27400) or through Steam, only when the player hosts or joins in the F10 menu.
//
// It does not touch the game's memory or code, installs nothing, downloads nothing, starts no program and writes only inside the
// game's "reframework" folder.
#include "channel.h"
#include "net.h"
#include "status.h"
#include "steam.h"
#include <mmsystem.h>
#include <dxgi1_4.h>
#include <psapi.h>
#include <cstdio>

namespace {
HMODULE g_self;

// Scripts of older versions of this same mod that would run next to these ones. Only these names, never those of another mod.
// Nothing is lost: they go to reframework\coop_guardados. Runs before REFramework loads the scripts.
void put_old_scripts_away() {
    const std::wstring autorun = game_dir() + L"\\reframework\\autorun\\", kept = game_dir() + L"\\reframework\\coop_guardados";
    for (const wchar_t* n : { L"coop_clone3.lua", L"coop_clone_multi.lua", L"coop_corrida.lua", L"coop_lobby.lua", L"coop_teste.lua", L"coop_dev.lua", L"coop_dev_arm.lua",
                              L"coop_0_medidor.lua", L"coop_clone_j5.lua", L"coop_clone_j6.lua", L"coop_clone_j7.lua", L"coop_clone_j8.lua" }) {
        if (!file_exists(autorun + n)) continue;
        make_dirs(kept);
        MoveFileExW((autorun + n).c_str(), (kept + L"\\" + n).c_str(), MOVEFILE_REPLACE_EXISTING);
    }
}
// the name above each partner uses two fonts that come with Windows; without them it uses the default one
void copy_fonts() {
    wchar_t win[MAX_PATH];
    if (!GetWindowsDirectoryW(win, MAX_PATH)) return;
    const std::wstring to = game_dir() + L"\\reframework\\fonts";
    make_dirs(to);
    CopyFileW((std::wstring(win) + L"\\Fonts\\segoeuib.ttf").c_str(), (to + L"\\coop_placa_b.ttf").c_str(), TRUE);
    CopyFileW((std::wstring(win) + L"\\Fonts\\seguisb.ttf").c_str(), (to + L"\\coop_placa_sb.ttf").c_str(), TRUE);
}
// "Copy" button of the menu: puts this PC's IP in the clipboard
void copy_text(const std::wstring& s) {
    if (!OpenClipboard(nullptr)) return;
    EmptyClipboard();
    if (HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, (s.size() + 1) * sizeof(wchar_t))) {
        memcpy(GlobalLock(h), s.c_str(), (s.size() + 1) * sizeof(wchar_t));
        GlobalUnlock(h);
        if (!SetClipboardData(CF_UNICODETEXT, h)) GlobalFree(h);
    }
    CloseClipboard();
}
// JSON without the spaces outside the quotes
Bytes compact(const Bytes& a) {
    Bytes o; o.reserve(a.size());
    bool quotes = false, escape = false;
    for (uint8_t x : a) {
        if (quotes) {
            if (escape) escape = false; else if (x == '\\') escape = true; else if (x == '"') quotes = false;
        } else {
            if (x == ' ' || x == '\t' || x == '\r' || x == '\n') continue;
            if (x == '"') quotes = true;
        }
        o.push_back(x);
    }
    return o;
}
bool letter(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'; }
bool address(char c) { return (c >= '0' && c <= '9') || c == '.'; }

// v121: one line per minute in memoria_log.txt, as the program does: the game's memory, Windows' memory and the video memory in use and allowed.
// Read only, on a thread of its own with the lowest priority.
void memory_log() {
    IDXGIAdapter3* card = nullptr;
    if (HMODULE dxgi = LoadLibraryExW(L"dxgi.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32)) {
        using Create = HRESULT(WINAPI*)(REFIID, void**);
        const Create create = reinterpret_cast<Create>(reinterpret_cast<void*>(GetProcAddress(dxgi, "CreateDXGIFactory1")));
        IDXGIFactory1* factory = nullptr;
        if (create && SUCCEEDED(create(__uuidof(IDXGIFactory1), reinterpret_cast<void**>(&factory)))) {
            IDXGIAdapter1* a = nullptr; uint64_t most = 0;
            for (UINT i = 0; factory->EnumAdapters1(i, &a) == S_OK; i++) { // the card with the most memory of its own
                DXGI_ADAPTER_DESC1 d{}; IDXGIAdapter3* a3 = nullptr;
                if (SUCCEEDED(a->GetDesc1(&d)) && d.DedicatedVideoMemory > most && SUCCEEDED(a->QueryInterface(__uuidof(IDXGIAdapter3), reinterpret_cast<void**>(&a3)))) {
                    if (card) card->Release();
                    card = a3; most = d.DedicatedVideoMemory;
                }
                a->Release();
            }
            factory->Release();
        }
    }
    const std::wstring file = data_file("memoria_log.txt");
    for (;;) {
        Sleep(60000);
        PROCESS_MEMORY_COUNTERS_EX p{}; p.cb = sizeof(p); MEMORYSTATUSEX m{}; m.dwLength = sizeof(m);
        if (!K32GetProcessMemoryInfo(GetCurrentProcess(), reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&p), sizeof(p)) || !GlobalMemoryStatusEx(&m) || !m.ullTotalPageFile) continue;
        SYSTEMTIME t; GetLocalTime(&t);
        const double total = m.ullTotalPageFile / 1e9, used = total - m.ullAvailPageFile / 1e9;
        char line[256]; int n = snprintf(line, 160, "%02d/%02d %02d:%02d jogo %.2f GB | Windows %.1f de %.1f GB (%.0f%%) | RAM %lu%%",
            t.wDay, t.wMonth, t.wHour, t.wMinute, p.PrivateUsage / 1e9, used, total, 100 * used / total, m.dwMemoryLoad);
        DXGI_QUERY_VIDEO_MEMORY_INFO v{};
        if (card && SUCCEEDED(card->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &v)) && v.CurrentUsage)
            n += snprintf(line + n, 60, " | video %.2f de %.2f GB", v.CurrentUsage / 1e9, v.Budget / 1e9);
        n += snprintf(line + n, 4, "\r\n");
        int64_t when = 0, size = 0;
        if (file_info(file, &when, &size) && size > 200000) DeleteFileW(file.c_str());
        const HANDLE h = CreateFileW(file.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (h == INVALID_HANDLE_VALUE) continue;
        DWORD done = 0; WriteFile(h, line, (DWORD)n, &done, nullptr); CloseHandle(h);
    }
}

void bridge() {
    // The RE4Coop program of other versions does this same job. If its window is open, it stays in charge and this waits.
    bool told = false;
    while (channel::other_program_active()) {
        if (!told) { told = true; note("plugin: o programa RE4Coop esta aberto; esperando ele fechar"); }
        Sleep(2000);
    }
    const bool port = net::bind_port();
    timeBeginPeriod(1);
    for (const char* f : { "conexao.json", "steam_pedido.json", "steam.json", "steam_fotos.json", "vivo.json", "copiar.json" }) DeleteFileW(data_file(f).c_str());
    write_whole(data_file("remote.json"), to_bytes("{}")); // left by the 2-player version
    channel::open();
    net::start();
    status::start();
    note("aberto v" + std::to_string(kModVersion) + " (dll)" + (port ? "" : " | a porta 27400 esta ocupada: hospedar por IP nao funciona"));

    const std::wstring request_file = data_file("conexao.json"), local = data_file("local.json");
    std::string mode = "parado", target, last_request;
    int64_t status_n = GetTickCount64() & 0x7FFFFFFF; // changes at each write; the menu knows this is running because it changes
    int64_t status_at = -100000, ping_at = -100000, sent_at = -100000, beat_at = -100000, steam_at = -100000, local_mark = 0;
    Bytes last_sent, from_channel;
    for (;;) {
        const int64_t now = now_ms();
        if (now - steam_at >= 100) {
            steam_at = now;
            const std::string g = status::my_game();
            steam::set_note(g + "/" + status::link());
            const std::string m = steam::step(g == "menu" || g == "jogando" || g == "erro");
            // the old request of the menu no longer counts: deleted, the same button works again later
            if (!m.empty()) { mode = m; target.clear(); last_request.clear(); DeleteFileW(request_file.c_str()); status_at = -100000; }
        }
        // request of the menu: {"modo":"hospedar"}, {"modo":"entrar","ip":"26.x.x.x"} or {"modo":"parar"}
        if (now - status_at >= 500) {
            status_at = now;
            net::set_signals(status::signals());
            status::work_out(mode);
            status::log_changes(mode);
            Bytes b;
            if (file_exists(request_file) && read_file(request_file, b) && !b.empty() && to_string(b) != last_request) {
                last_request = to_string(b);
                const std::string want = json_text(last_request, "modo", letter), ip = json_text(last_request, "ip", address);
                // hosting by IP with the Steam room open: the room stays, both ways work at the same time
                if (want == "parar" || (want == "entrar" && !ip.empty()) || (want == "hospedar" && !net::hosting())) steam::stop();
                if (want == "hospedar") { net::host(); mode = "hospedar"; target.clear(); }
                else if (want == "entrar") {
                    net::Endpoint e; e.port = (uint16_t)kPort;
                    if (net::parse_ip(ip, &e.ip)) { net::join(e); mode = "entrar"; target = net::ip_text(e.ip); }
                }
                else if (want == "parar") { net::leave(); mode = "parado"; target.clear(); }
            }
            const std::wstring copy = data_file("copiar.json");
            if (file_exists(copy) && read_file(copy, b)) {
                DeleteFileW(copy.c_str());
                const std::string ip = json_text(to_string(b), "ip", address);
                if (!ip.empty()) copy_text(wide(ip));
            }
            const std::string s = "{\"n\":" + std::to_string(++status_n) + ",\"versao\":" + std::to_string(kModVersion) + ",\"modo\":\"" + mode + "\",\"parceiro\":\"" + target + "\","
                + net::status_json() + ",\"meus_ips\":\"" + status::my_ips() + "\"" + status::fields() + "}";
            channel::status(s);
            write_later(data_file("status.json"), to_bytes(s));
        }
        // the game's packet, at the moment the scripts write it
        Bytes fresh;
        const bool is_fresh = channel::read(fresh);
        if (is_fresh) from_channel = fresh;
        if (now - beat_at >= 100) { beat_at = now; channel::beat(); }
        const bool listens = net::someone_listens();
        if (listens) {
            int64_t mtime = 0, size = 0;
            if (is_fresh) { net::send_packet(from_channel); last_sent = from_channel; sent_at = now; }
            else if (!from_channel.empty() && (channel::packet_age() < 60 || !file_info(local, &mtime, &size) || mtime <= channel::packet_utc())) {
                // the game stopped writing (loading): repeats the last one every 100 ms, for up to a minute
                if (now - sent_at >= 100) {
                    sent_at = now;
                    if (utc_100ns() - channel::packet_utc() < 600000000LL) { net::send_packet(from_channel); last_sent = from_channel; }
                }
            } else if (file_info(local, &mtime, &size) && utc_100ns() - mtime < 600000000LL && ((mtime ^ size) != local_mark || now - sent_at >= 100)) {
                Bytes b; // the scripts are not using the channel: through the .json file
                read_file(local, b);
                local_mark = mtime ^ size;
                if (b.size() <= 12 || b.back() != '}') local_mark = 0; // half written: again in the next turn
                else if (now - sent_at >= 100 || b != last_sent) { net::send_packet(compact(b)); last_sent = b; sent_at = now; }
            }
        }
        if (now - ping_at >= 250) {
            ping_at = now;
            net::keep_alive();
            const std::string p = net::ping_json();
            channel::ping(p);
            if (!channel::game_reads()) write_later(data_file("ping.json"), to_bytes(p));
        }
        Sleep(listens ? 1 : 5);
    }
}
} // namespace

extern "C" __declspec(dllexport) void reframework_plugin_required_version(REFrameworkPluginVersion* v) {
    v->major = REFRAMEWORK_PLUGIN_VERSION_MAJOR;
    v->minor = 0; // only the oldest functions are used
    v->patch = 0;
    v->game_name = "RE4";
}
extern "C" __declspec(dllexport) bool reframework_plugin_initialize(const REFrameworkPluginInitializeParam* p) {
    set_module(g_self);
    make_dirs(data_file("").substr(0, data_file("").size() - 1));
    put_old_scripts_away();
    copy_fonts();
    for (const wchar_t* n : { L"Re4-Co-op.dll", L"re4_multiplayer.dll" }) // other multiplayer mods change the same things
        if (file_exists(game_dir() + L"\\reframework\\plugins\\" + n)) {
            note("plugin: outro mod multiplayer instalado: " + utf8(n));
            if (p && p->functions && p->functions->log_warn) p->functions->log_warn("[RE4 Coop 4P] %s is another multiplayer mod. Keep only one of them.", utf8(n).c_str());
        }
    steam::start(p);
    start_thread(bridge, THREAD_PRIORITY_ABOVE_NORMAL);
    start_thread(memory_log, THREAD_PRIORITY_LOWEST);
    return true;
}
BOOL WINAPI DllMain(HINSTANCE self, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) { g_self = self; DisableThreadLibraryCalls(self); }
    return TRUE;
}
