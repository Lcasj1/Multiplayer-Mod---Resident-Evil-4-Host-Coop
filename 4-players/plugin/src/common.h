// RE4 Coop 4P - network plugin for REFramework. Shared helpers.
#pragma once
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

// Same number as coop_versao in posicao.lua and as the RE4Coop-4P-v15 program: the two can play together.
constexpr int kModVersion = 4015;
constexpr int kPort = 27400;     // UDP port of the co-op
constexpr int kMaxPlayers = 4;

using Bytes = std::vector<uint8_t>;

class Mutex {
public:
    Mutex() { InitializeCriticalSection(&cs_); }
    void lock() { EnterCriticalSection(&cs_); }
    void unlock() { LeaveCriticalSection(&cs_); }
private:
    CRITICAL_SECTION cs_;
};
class Guard {
public:
    explicit Guard(Mutex& m) : m_(m) { m_.lock(); }
    ~Guard() { m_.unlock(); }
    Guard(const Guard&) = delete;
    Guard& operator=(const Guard&) = delete;
private:
    Mutex& m_;
};

int64_t now_ms();                 // steady clock
int64_t ticks();                  // steady clock, finest unit
int64_t ticks_per_second();
int64_t utc_100ns();              // wall clock, in the unit of file times

void start_thread(void (*fn)(), int priority = THREAD_PRIORITY_NORMAL);

// Folders. The plugin only writes inside the game's "reframework" folder.
void set_module(HMODULE self);
const std::wstring& game_dir();
std::wstring data_file(const char* name);   // reframework\data\coop\<name>
void make_dirs(const std::wstring& path);
bool file_exists(const std::wstring& path);
bool file_info(const std::wstring& path, int64_t* mtime_100ns, int64_t* size);
bool read_file(const std::wstring& path, Bytes& out);      // never blocks the game from writing
bool write_whole(const std::wstring& path, const Bytes& data); // the reader sees the old file or the new one, never half
void write_later(const std::wstring& path, Bytes data);    // same, from a background thread; only the newest version is written

void note(const std::string& line);                        // reframework\data\coop\conexao_log.txt (never holds IPs or accounts)

Bytes to_bytes(const std::string& s);
std::string to_string(const Bytes& b);
std::string utf8(const std::wstring& w);
std::wstring wide(const std::string& s);
std::string json_escape(const std::string& s);
// value of "key":"value" when every character is accepted by ok(); "" when missing
std::string json_text(const std::string& json, const char* key, bool (*ok)(char));
bool json_int(const std::string& json, const char* key, int* out);
bool random_bytes(void* p, size_t n);
