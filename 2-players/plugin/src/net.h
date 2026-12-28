// The co-op session of two players: one hosts, the other joins. The packets are the same as the ones of the RE4Coop-v118 program, so
// the two versions can play together.
//  * The host only takes as partner whoever sends back, in a PONG, the number that was mailed to its address in a PING. A stray packet
//    from the internet, or one with a false address, does not get into the session and gets nothing but a reply of the same size.
//  * While a partner is there, nobody else gets in.
//  * Someone who came through Steam (steam.cpp) appears here with an address of its own in 127.77.0.0/16 that never leaves this PC.
//  * Twice a second each side says how its game is doing (INF1), so a player still on the title screen is not shown as "not connected".
//  * Some networks let small packets through and drop fragmented ones. If the partner says for 4 s that nothing arrives, the packet goes
//    in pieces of up to 1000 bytes (PART).
// Messages: PING + 8 bytes, PONG + the same 8 bytes, INF1 (version, signals), PART (a piece), or the game's packet itself, which is JSON.
// Data goes only to the PC of the partner. There is no server and nothing is collected.
#pragma once
#include "common.h"

namespace net {
struct Endpoint {
    uint32_t ip = 0;      // a.b.c.d in the order of the bytes, as in sockaddr_in
    uint16_t port = 0;    // host order; 0 = no address
    bool set() const { return port != 0; }
    bool operator==(const Endpoint& o) const { return ip == o.ip && port == o.port; }
};
Endpoint steam_endpoint(uint16_t number);
bool is_steam(const Endpoint& e);
bool parse_ip(const std::string& s, uint32_t* ip);
std::string ip_text(uint32_t ip);

enum Signals { kOpen = 1, kMod = 2, kPlaying = 4, kReceiving = 8, kKnowsPieces = 16 };

bool bind_port();                       // false = the co-op port is taken by another program
void start();
void host();
void join(const Endpoint& host);
void leave();
void keep_alive();                      // every 250 ms
void send_info(int signals);            // every 500 ms
void received(const Bytes& packet, const Endpoint& from);
void send_packet(const Bytes& json);

bool hosting();
bool has_partner();                     // there is an address to talk to (when joining, even before it answers)
bool linked();                          // the partner's PC answers
bool receiving();                       // and the data of their game arrives
int their_signals();                    // -1 = their version does not say, -2 = not known yet
int their_version();                    // 0 = not known
int64_t waiting_ms();
bool goes_to(const Endpoint& e);
uint32_t partner_ip();                  // 0 = none
bool in_pieces();
std::string ping_json();
}
