//  Golden vectors for the egg search in src/games/pokemon/frlg/rng (egg_search.ml),
//  computed by the fork's C++ (D6: the C++ is the oracle). Each output line holds
//  its inputs and the C++'s outputs, as in generate_golden.cpp. regen_golden.sh
//  builds and runs this; see it for the command.
//
//  Usage: generate_egg_golden <fixtures dir>

#include <cinttypes>
#include <cstdio>
#include <string>
#include <vector>
#include "Pokemon/Pokemon_AdvRng.h"

using namespace PokemonAutomation;
using namespace PokemonAutomation::Pokemon;

//  Free functions of Pokemon_AdvRng.cpp that its header does not declare.
namespace PokemonAutomation{
namespace Pokemon{
bool egg_held_at_state(uint32_t state, AdvEggCompatibility compatibility);
AdvEggResult egg_from_pickup_state(AdvRngState state, uint16_t held_pid_half);
}
}

//  link_stubs.cpp names the resource folder; the egg lines read no resource.
std::string RESOURCES;

namespace{

const std::vector<uint16_t> SEEDS{0x0000, 0x5a0e, 0x11c7, 0xffff};
const AdvRngMethod METHODS[] = {AdvRngMethod::Method1, AdvRngMethod::Method2, AdvRngMethod::Method3, AdvRngMethod::Method4};
const AdvEggCompatibility COMPATIBILITIES[] = {AdvEggCompatibility::low, AdvEggCompatibility::medium, AdvEggCompatibility::high};

const char* method_text(AdvRngMethod method){
    switch (method){
    case AdvRngMethod::Method1: return "m1";
    case AdvRngMethod::Method2: return "m2";
    case AdvRngMethod::Method3: return "m3";
    case AdvRngMethod::Method4: return "m4";
    default: return "any";
    }
}

std::string ivs_text(const AdvIVs& ivs){
    char buffer[64];
    std::snprintf(buffer, sizeof(buffer), "%d %d %d %d %d %d",
        ivs.hp, ivs.attack, ivs.defense, ivs.spatk, ivs.spdef, ivs.speed);
    return buffer;
}

//  The parents every egg and search line uses.
AdvIVs PARENT_A{31, 31, 31, 31, 31, 31};
AdvIVs PARENT_B{0, 1, 2, 3, 4, 5};

//  held SEED ADVANCE : low medium high (1 = an egg) and the PID's low half.
void held_lines(FILE* out){
    for (uint16_t seed : SEEDS){
        AdvRngEggSearcher searcher(seed, 0, seed, 0);
        for (uint64_t a = 0; a < 40; a++){
            std::fprintf(out, "held %04x %" PRIu64 " :", seed, a);
            for (AdvEggCompatibility c : COMPATIBILITIES){
                std::fprintf(out, " %d", (int)egg_held_at_state(searcher.held_state.s0, c));
            }
            std::fprintf(out, " %04x\n", (((searcher.held_state.s1) >> 16) % 0xfffe) + 1);
            searcher.advance_held_state();
        }
    }
}

//  egg SEED ADVANCE METHOD LOW : PID, gender value, nature, ability, the egg's
//  own IVs, the inheritance (0 none, 1 parent A, 2 parent B), the final IVs.
void egg_lines(FILE* out){
    const std::vector<uint16_t> lows{0x0001, 0x5a0e, 0xfffe};
    for (uint16_t seed : SEEDS){
        for (AdvRngMethod method : METHODS){
            AdvRngState state = AdvRngSearcher(seed, 0, method).state;
            for (uint64_t a = 0; a < 30; a++){
                uint16_t low = lows[a % lows.size()];
                AdvEggResult e = egg_from_pickup_state(state, low);
                AdvPokemonResult p = egg_to_pokemon(e, PARENT_A, PARENT_B);
                std::fprintf(out, "egg %04x %" PRIu64 " %s %04x : %08x %d %d %d %s %s %s\n",
                    seed, a, method_text(method), low, e.pid, e.gender, (int)e.nature, (int)e.ability,
                    ivs_text(e.ivs).c_str(), ivs_text(e.inherited_ivs).c_str(), ivs_text(p.ivs).c_str());
                AdvRngSearcher next(seed, state, false);
                next.advance_state();
                state = next.state;
            }
        }
    }
}

const char* compatibility_text(AdvEggCompatibility c){
    switch (c){
    case AdvEggCompatibility::high: return "high";
    case AdvEggCompatibility::medium: return "medium";
    default: return "low";
    }
}

IvRanges all_ivs(int8_t low, int8_t high){
    IvRange r{low, high};
    return {r, r, r, r, r, r};
}

struct Search{
    AdvRngFilters filters;
    AdvEggCompatibility compatibility;
    uint16_t tsv;
    std::vector<uint16_t> held_seeds;
    uint64_t held_min, held_max;
    std::vector<uint16_t> pickup_seeds;
    uint64_t pickup_min, pickup_max;
};

std::string seeds_text(const std::vector<uint16_t>& seeds){
    std::string text;
    for (uint16_t seed : seeds){
        char buffer[8];
        std::snprintf(buffer, sizeof(buffer), "%s%04x", text.empty() ? "" : ",", seed);
        text += buffer;
    }
    return text;
}

//  search COMPAT HELD_SEEDS MIN MAX PICKUP_SEEDS MIN MAX FILTER : the hit count,
//  then held seed:advance/pickup seed:advance:method per hit. FILTER is
//  generate_golden.cpp's filter text.
void search_line(FILE* out, Search& s){
    AdvRngEggSearcher searcher(s.held_seeds[0], 0, s.pickup_seeds[0], 0);
    auto hits = searcher.search(s.filters, s.held_seeds, s.held_min, s.held_max,
        s.pickup_seeds, s.pickup_min, s.pickup_max, PARENT_A, PARENT_B, s.compatibility, 126, s.tsv);
    const IvRanges& r = s.filters.ivs;
    std::fprintf(out, "search %s %s %" PRIu64 " %" PRIu64 " %s %" PRIu64 " %" PRIu64
        " %s %d %d %d %d %d-%d %d-%d %d-%d %d-%d %d-%d %d-%d 126 %04x : %zu",
        compatibility_text(s.compatibility), seeds_text(s.held_seeds).c_str(), s.held_min, s.held_max,
        seeds_text(s.pickup_seeds).c_str(), s.pickup_min, s.pickup_max,
        method_text(s.filters.method), (int)s.filters.nature, (int)s.filters.ability,
        (int)s.filters.gender, (int)s.filters.shiny,
        r.hp.low, r.hp.high, r.attack.low, r.attack.high, r.defense.low, r.defense.high,
        r.spatk.low, r.spatk.high, r.spdef.low, r.spdef.high, r.speed.low, r.speed.high,
        s.tsv, hits.size());
    for (auto& h : hits){
        std::fprintf(out, " %04x:%" PRIu64 "/%04x:%" PRIu64 ":%s", h.first.seed, h.first.advance,
            h.second.seed, h.second.advance, method_text(h.second.method));
    }
    std::fprintf(out, "\n");
}

void search_lines(FILE* out){
    AdvRngFilters any{"", 0, AdvGender::Any, AdvNature::Any, AdvAbility::Any, all_ivs(0, 31), AdvShinyType::Any, AdvRngMethod::Any};
    AdvRngFilters m1 = any;
    m1.method = AdvRngMethod::Method1;
    AdvRngFilters shiny = any;
    shiny.shiny = AdvShinyType::Star;
    AdvRngFilters adamant_31 = any;
    adamant_31.nature = AdvNature::Adamant;
    adamant_31.ivs.hp = {31, 31};
    adamant_31.ivs.attack = {31, 31};
    std::vector<Search> searches{
        {any, AdvEggCompatibility::medium, 0, {0x5a0e}, 0, 10, {0x11c7}, 0, 2},
        {m1, AdvEggCompatibility::high, 0, {0x0000, 0x5a0e}, 0, 8, {0x11c7, 0xffff}, 0, 1},
        {m1, AdvEggCompatibility::low, 0, {0x5a0e}, 100, 160, {0x11c7}, 200, 203},
        {shiny, AdvEggCompatibility::medium, 0x5a0e, {0x5a0e}, 0, 40, {0x11c7}, 0, 3000},
        {adamant_31, AdvEggCompatibility::high, 0, {0x11c7}, 0, 20, {0x5a0e}, 0, 400},
    };
    for (Search& s : searches){
        search_line(out, s);
    }
}

}

int main(int argc, char** argv){
    if (argc != 2){
        std::fprintf(stderr, "usage: generate_egg_golden <fixtures dir>\n");
        return 2;
    }
    std::string path = std::string(argv[1]) + "/egg_search.txt";
    FILE* out = std::fopen(path.c_str(), "w");
    if (out == nullptr){
        std::perror(path.c_str());
        return 1;
    }
    held_lines(out);
    egg_lines(out);
    search_lines(out);
    std::fclose(out);
    return 0;
}
