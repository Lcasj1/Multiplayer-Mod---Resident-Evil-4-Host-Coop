// Finds out what is missing for the two to play together and says it to the F10 menu (fields m, d and h of status.json).
#pragma once
#include "common.h"
namespace status {
void start();
void look();                              // every second: how is my game?
void work_out(const std::string& mode);   // how is the connection?
void must_reopen();                       // the 4-player version was in the folder: this only works from the next start of the game
void log_changes(const std::string& mode);
bool reopen();
std::string my_game();                    // abrindo, script, reabrir, erro, menu, jogando
std::string link();
std::string my_ips();                     // Radmin VPN (26.x) first
std::string fields();
int signals();
}
