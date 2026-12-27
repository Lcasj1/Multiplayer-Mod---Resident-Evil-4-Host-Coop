// The co-op session. The host is player 1; guests are 2, 3 and 4.
//  * The host checks each guest (the guest sends back a number that was mailed to its address), gives it a seat and sends the list.
//  * Everyone gets everyone's packet. Guest to guest goes DIRECT when the two PCs reach each other and that way is not slower;
//    otherwise the host passes it on. The sender says in the packet to whom the host has to pass it.
//  * Someone who came through Steam (steam.cpp) appears here with an address of its own in 127.77.0.0/16 that never leaves this PC.
//  * Packets are compressed and numbered: a repeated or late one is dropped, whichever way it came.
//  * Whoever drops and comes back within a minute keeps the same player number.
//  * Each player tells the host how its game is doing ('I'); the host puts it all in the list, so everybody knows who is still on
//    the title screen instead of seeing "nobody connected".
//  * Some networks let small packets through and drop fragmented ones. If someone says for 4 s that nothing arrives, the packet
//    goes to them in pieces of up to 1000 bytes ('F').
// Messages: 'R' '4' 'Q' type ... H hello, C check, W list, N refused, I my game, D data, F piece, P ping, O pong, X left
// Data goes only to the PCs of the players in the session. There is no server and nothing is collected.
#pragma once
#include "common.h"

namespace net {
struct Endpoint {
    uint32_t ip = 0;      // a.b.c.d in the order of the bytes, as in sockaddr_in
    uint16_t port = 0;    // host order; 0 = no address
    bool set() const { return port != 0; }
    bool operator==(const Endpoint& o) const { return ip == o.ip && port == o.port; }
    bool loopback() const { return (ip & 0xFF) == 127; }
};
Endpoint steam_endpoint(uint16_t number);
bool is_steam(const Endpoint& e);
bool parse_ip(const std::string& s, uint32_t* ip);
std::string ip_text(uint32_t ip);

enum Signals { kOpen = 1, kMod = 2, kPlaying = 4 };

bool bind_port();                       // false = the co-op port is taken by another program
void start();
void host();
void join(const Endpoint& host);
void leave();
void keep_alive();                      // every 250 ms
void received(Bytes& packet, const Endpoint& from);
void send_packet(const Bytes& json);
void set_signals(int s);

bool hosting();
int me();                               // my player number; 0 = not in a session
int refused();                          // 0 no, 1 full, 2 different version
bool connected();
bool had_company();
bool two_player_knocking();             // someone with the 2-player version tried to get in
int64_t waiting_ms();
bool goes_to(const Endpoint& e);
uint32_t host_ip();                     // 0 = none
bool in_pieces();
bool someone_listens();
std::string player_state(int i);        // ok, ligando, fechado, mod, menu, chegando or ""
std::string ping_json();
std::string status_json();
}
