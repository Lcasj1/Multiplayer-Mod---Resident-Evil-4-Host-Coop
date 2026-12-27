// How this plugin and the Lua scripts exchange data: two files in reframework\data\coop that stay open the whole time.
//   canal2_exe.bin (plugin -> scripts). Another name and magic, so it never mixes with the channel of the 4-player version
//     0      head: magic, beat, echo (number of the last game head read here), packet of the partner, status, ping, beat
//     4096   status, 2 banks of 8 KB          24576  ping, 2 banks of 1 KB
//     65536  packets: 4 banks of 128 KB
//   canal2_jogo.bin (scripts -> plugin)
//     0      head: magic, number, echo (beat it read), packet, alive, log, number
//     1024   alive, 2 banks of 1 KB
//     65536  packets: 4 banks of 128 KB; then logs: 8 banks of 128 KB (file name, line break, content)
// Every block is { number, size, data, number } in bank number % banks, and the head only changes after the block is complete, so
// the reader sees a whole block or waits. Each side trusts the other only while its numbers CHANGE. If they stop for 1.5 s, both
// go back to the .json files of the same folder. The other half of this is in posicao.lua.
#pragma once
#include "common.h"

namespace channel {
bool other_program_active();          // is a RE4Coop program (2 or 4 players) or the 4-player plugin writing to this folder?
void open();
void beat();
bool partner(uint32_t number, const Bytes& packet);  // false = it did not fit: use the .json file
void status(const std::string& json);
void ping(const std::string& json);
bool read(Bytes& packet);             // true = a new packet from the game
bool game_reads();                    // the scripts are reading the channel now
int64_t packet_age();                 // ms since the last packet of a game in progress
int64_t packet_utc();                 // when the last packet arrived (0 = none)
bool alive(std::string& json);        // the sign of life of the scripts, when it is recent
}
