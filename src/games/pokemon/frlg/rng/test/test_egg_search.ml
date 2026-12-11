(* The egg search against the C++'s golden vectors
   (fixtures/egg_search.txt) and PokeFinder's Gen 3 egg vectors for the
   Ruby/Sapphire/FireRed/LeafGreen methods (fixtures/egg_pokefinder.txt). *)

open Frlg_rng

let records =
  Fixture_lines.read "fixtures/egg_search.txt"
  @ Fixture_lines.read "fixtures/egg_pokefinder.txt"

let ivs_of = function
  | [ hp; attack; defense; spatk; spdef; speed ] ->
      { Pokemon_generation.hp; attack; defense; spatk; spdef; speed }
  | _ -> failwith "six IVs"

let parents_of a b = { Egg_search.parent_a = ivs_of a; parent_b = ivs_of b }
let golden_parents = parents_of [ 31; 31; 31; 31; 31; 31 ] [ 0; 1; 2; 3; 4; 5 ]
let all_31 = parents_of [ 31; 31; 31; 31; 31; 31 ] [ 31; 31; 31; 31; 31; 31 ]

let ivs_text (v : Pokemon_generation.ivs) =
  Printf.sprintf "%d %d %d %d %d %d" v.hp v.attack v.defense v.spatk v.spdef
    v.speed

let parent_number = function
  | None -> 0
  | Some Egg_search.Parent_a -> 1
  | Some Parent_b -> 2

let inheritance_text (i : Egg_search.inheritance) =
  [ i.hp; i.attack; i.defense; i.spatk; i.spdef; i.speed ]
  |> List.map (fun p -> string_of_int (parent_number p))
  |> String.concat " "

let compatibilities = Egg_search.[ Low; Medium; High ]

let held = function
  | [ seed; advance ] ->
      let st =
        Rng_state.of_seed ~seed:(Fixture_lines.hex seed)
          ~advance:(int_of_string advance) Any
      in
      List.map
        (fun c -> if Egg_search.egg_held c st then "1" else "0")
        compatibilities
      @ [ Printf.sprintf "%04x" (Egg_search.held_pid_low st) ]
      |> String.concat " "
  | _ -> failwith "held: seed advance"

let egg = function
  | [ seed; advance; m; low ] ->
      let st =
        Rng_state.of_seed ~seed:(Fixture_lines.hex seed)
          ~advance:(int_of_string advance)
          (Search_fixture.rng_method m)
      in
      let e =
        Egg_search.egg_of_pickup st ~held_pid_low:(Fixture_lines.hex low)
      in
      let p = Egg_search.pokemon_of_egg e golden_parents in
      Printf.sprintf "%08x %d %d %d %s %s %s" e.pid e.gender_value e.nature
        e.ability (ivs_text e.ivs)
        (inheritance_text e.inheritance)
        (ivs_text p.ivs)
  | _ -> failwith "egg: seed advance method low"

let compatibility_of = function
  | "low" -> Egg_search.Low
  | "medium" -> Medium
  | "high" -> High
  | text -> failwith ("not a compatibility: " ^ text)

let range seeds low high =
  {
    Egg_search.seeds = Search_fixture.seeds seeds;
    min_advance = int_of_string low;
    max_advance = int_of_string high;
  }

let hits_text hits =
  List.map
    (fun { Egg_search.held; pickup } ->
      Printf.sprintf "%04x:%d/%04x:%d:%s" held.seed held.advance pickup.seed
        pickup.advance
        (Search_fixture.method_text pickup.rng_method))
    hits
  |> List.cons (string_of_int (List.length hits))
  |> String.concat " "

let search = function
  | compat :: hs :: hmin :: hmax :: ps :: pmin :: pmax :: filter ->
      let filters, trainer = Search_fixture.filters filter in
      Egg_search.search filters trainer (compatibility_of compat) golden_parents
        ~held:(range hs hmin hmax) ~pickup:(range ps pmin pmax)
      |> hits_text
  | _ -> failwith "search: compat held min max pickup min max filter"

(* PokeFinder's trainer: TID 12345, SID 54321. *)
let pokefinder_tsv = 12345 lxor 54321

let shiny_number pid =
  match
    Pokemon_generation.shiny_type_of_pid pid ~tid_xor_sid:pokefinder_tsv
  with
  | Normal -> 0
  | Star -> 1
  | Square -> 2

let pokefinder = function
  | [ m; held_advance; pickup_advance ] ->
      let held =
        Rng_state.of_seed ~seed:0 ~advance:(int_of_string held_advance) Any
      in
      let pickup =
        Rng_state.of_seed ~seed:0
          ~advance:(int_of_string pickup_advance)
          (Search_fixture.rng_method m)
      in
      let e = Egg_search.generate ~held ~pickup in
      let p = Egg_search.pokemon_of_egg e all_31 in
      Printf.sprintf "%08x %s %s %d %d %d" p.pid (ivs_text p.ivs)
        (inheritance_text e.inheritance)
        p.nature p.ability (shiny_number p.pid)
  | _ -> failwith "pokefinder: method held pickup"

(* PokeFinder's search: every egg, held and pickup seed 0, advances 0 to 9,
   compatibility 70. *)
let pokefinder_search = function
  | [ m ] ->
      let any =
        "25 2 2 3 0-31 0-31 0-31 0-31 0-31 0-31 126 0000"
        |> String.split_on_char ' '
      in
      let filters, trainer = Search_fixture.filters (m :: any) in
      let tens = range "0000" "0" "9" in
      let hits =
        Egg_search.search filters trainer High all_31 ~held:tens ~pickup:tens
      in
      List.map
        (fun { Egg_search.held; pickup } ->
          Printf.sprintf "%d:%d" held.advance pickup.advance)
        hits
      |> List.cons (string_of_int (List.length hits))
      |> String.concat " "
  | _ -> failwith "pokefinder_search: method"

let () =
  let check = Fixture_lines.check_op records in
  check "held" held;
  check "egg" egg;
  check "search" search;
  check "pokefinder" pokefinder;
  check "pokefinder_search" pokefinder_search;
  Table_test.finish ()
