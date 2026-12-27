// Playing through Steam, with invites. Uses the steam_api64.dll the game itself already loaded and started, with the account that is
// already open: nothing is installed, and no password or token is ever seen or asked.
//   * The room is a Steam lobby for friends with 4 seats. Each guest connects only to the host, and the host passes the data on.
//   * Packets go through ISteamNetworkingSockets, directly between the PCs or through Valve's servers. Steam picks the way.
//   * For net.cpp each person who came through Steam is just one more address (127.77.0.1:n), so the session works the same by
//     IP and by Steam, and the two can be mixed.
// What the menu shows and asks goes through steam.json, steam_fotos.json and steam_pedido.json in reframework\data\coop.
#pragma once
#include "common.h"
#include "../third_party/reframework/API.h"



namespace steam {
void start(const REFrameworkPluginInitializeParam* ref);
void send(uint16_t number, const uint8_t* p, size_t n);
// called every 100 ms by the bridge. Returns the new mode ("hospedar", "entrar", "parado") when Steam changes the session, or ""
std::string step(bool scripts_running);
void stop();                 // the player chose the other way (IP) or disconnected
bool active();               // the session of now is through Steam
const char* why_not();       // guest that cannot connect: "saiu" = the host left, "falhou" = many attempts and nothing, "" = still early or connected
bool someone_in_room();
void set_note(const std::string& state); // how this PC is doing, for the log of the others
}
