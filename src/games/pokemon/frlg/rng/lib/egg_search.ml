module G = Pokemon_generation

type compatibility = Low | Medium | High

let compatibility_of_name = function
  | "low" -> Ok Low
  | "medium" -> Ok Medium
  | "high" -> Ok High
  | other ->
      Error
        (Printf.sprintf "compatibility is %s, not low, medium or high" other)

let compatibility_name : compatibility -> string = function
  | Low -> "low"
  | Medium -> "medium"
  | High -> "high"

type parent = Parent_a | Parent_b

type inheritance = {
  hp : parent option;
  attack : parent option;
  defense : parent option;
  spatk : parent option;
  spdef : parent option;
  speed : parent option;
}

type egg = {
  pid : int;
  gender_value : int;
  nature : int;
  ability : int;
  ivs : G.ivs;
  inheritance : inheritance;
}

type parents = { parent_a : G.ivs; parent_b : G.ivs }
type range = { seeds : int list; min_advance : int; max_advance : int }
type hit = { held : Rng_state.t; pickup : Rng_state.t }

let half_bits = 16
let high_half state = state lsr half_bits
let percent_scale = 100
let max_roll = 0xffff
let low_chance = 20
let medium_chance = 50
let high_chance = 70

let threshold = function
  | Low -> low_chance
  | Medium -> medium_chance
  | High -> high_chance

let egg_held compatibility (st : Rng_state.t) =
  high_half st.s0 * percent_scale / max_roll < threshold compatibility

(* The held half is never 0: the game adds 1 to a roll below 0xfffe. *)
let held_rolls = 0xfffe
let held_pid_low (st : Rng_state.t) = (high_half st.s1 mod held_rolls) + 1

let rec advance_by n st =
  if n <= 0 then st else advance_by (n - 1) (Rng_state.next st)

(* Steps from the PID's high half to the first IV word, from it to the
   second, and from that to the first inheritance draw. *)
let iv1_steps : Rng_state.rng_method -> int = function
  | Method2 | Method4 -> 1
  | Method1 | Method3 | Any -> 2

let iv2_steps : Rng_state.rng_method -> int = function
  | Method2 -> 2
  | Method1 | Method3 | Method4 | Any -> 1

let inheritance_steps : Rng_state.rng_method -> int = function
  | Method3 | Method4 -> 3
  | Method1 | Method2 | Any -> 2

let iv_mask = 0x1f
let iv_bits = 5
let iv state k = (high_half state lsr (iv_bits * k)) land iv_mask

(* Stat numbers as the game draws them: HP, Attack, Defense, Speed,
   Sp. Atk, Sp. Def. *)
let stat_count = 6
let last_stat = stat_count - 1
let remove_at i l = List.filteri (fun j _ -> j <> i) l

(* Each draw picks a position in the stats left, then removes the position
   numbered like the picked stat (none past the list's end), as the game
   does: a stat can be picked twice, the later parent winning. *)
let picks (st : Rng_state.t) =
  let parent s = if high_half s mod 2 = 0 then Parent_a else Parent_b in
  let left = List.init stat_count Fun.id in
  let stat0 = List.nth left (high_half st.s0 mod 6) in
  let left = remove_at stat0 left in
  let stat1 = List.nth left (high_half st.s1 mod 5) in
  let left = if stat1 < last_stat then remove_at stat1 left else left in
  let stat2 = List.nth left (high_half st.s2 mod 4) in
  [ (stat0, parent st.s3); (stat1, parent st.s4); (stat2, parent st.s5) ]

let inheritance_of picks =
  let from stat =
    List.fold_left
      (fun acc (s, p) -> if s = stat then Some p else acc)
      None picks
  in
  {
    hp = from 0;
    attack = from 1;
    defense = from 2;
    speed = from 3;
    spatk = from 4;
    spdef = from 5;
  }

let gender_mask = 0xff

let egg_of_pickup (st : Rng_state.t) ~held_pid_low =
  let m = st.rng_method in
  let first = advance_by (iv1_steps m) st in
  let second = advance_by (iv2_steps m) first in
  let draws = advance_by (inheritance_steps m) second in
  let pid = (high_half st.s0 lsl half_bits) lor held_pid_low in
  let ivs : G.ivs =
    {
      hp = iv first.s0 0;
      attack = iv first.s0 1;
      defense = iv first.s0 2;
      speed = iv second.s0 0;
      spatk = iv second.s0 1;
      spdef = iv second.s0 2;
    }
  in
  {
    pid;
    gender_value = pid land gender_mask;
    nature = G.nature_of_pid pid;
    ability = G.ability_of_pid pid;
    ivs;
    inheritance = inheritance_of (picks draws);
  }

let generate ~held ~pickup =
  egg_of_pickup pickup ~held_pid_low:(held_pid_low held)

let pick parents own = function
  | None -> own
  | Some Parent_a -> parents.parent_a
  | Some Parent_b -> parents.parent_b

let pokemon_of_egg (egg : egg) parents : G.result =
  let i = egg.inheritance and own = egg.ivs in
  let from p get = get (pick parents own p) in
  {
    pid = egg.pid;
    gender_value = egg.gender_value;
    nature = egg.nature;
    ability = egg.ability;
    ivs =
      {
        hp = from i.hp (fun v -> v.G.hp);
        attack = from i.attack (fun v -> v.G.attack);
        defense = from i.defense (fun v -> v.G.defense);
        spatk = from i.spatk (fun v -> v.G.spatk);
        spdef = from i.spdef (fun v -> v.G.spdef);
        speed = from i.speed (fun v -> v.G.speed);
      };
  }

let pickup_methods : Rng_state.rng_method list =
  [ Method1; Method2; Method3; Method4 ]

let allowed (filters : Target_search.filters) m =
  filters.rng_method = Any || filters.rng_method = m

let advances range =
  if range.max_advance < range.min_advance then []
  else
    List.init
      (range.max_advance - range.min_advance + 1)
      (( + ) range.min_advance)

(* One pickup state's hit, if its hatched Pokémon passes. *)
let pickup_hit filters trainer parents ~held ~held_pid_low pickup =
  let egg = egg_of_pickup pickup ~held_pid_low in
  if Target_search.matches filters trainer (pokemon_of_egg egg parents) then
    Some { held; pickup }
  else None

let states range rng_method seed =
  List.map
    (fun advance -> Rng_state.of_seed ~seed ~advance rng_method)
    (advances range)

(* In the search's order: seed, then method, then advance. *)
let pickup_states filters range =
  let methods = List.filter (allowed filters) pickup_methods in
  List.concat_map
    (fun seed -> List.concat_map (fun m -> states range m seed) methods)
    range.seeds

let held_hits filters trainer parents pickups held =
  let held_pid_low = held_pid_low held in
  List.filter_map
    (pickup_hit filters trainer parents ~held ~held_pid_low)
    pickups

let search filters trainer compatibility parents ~held ~pickup =
  let pickups = pickup_states filters pickup in
  List.concat_map (states held Any) held.seeds
  |> List.filter (egg_held compatibility)
  |> List.concat_map (held_hits filters trainer parents pickups)
