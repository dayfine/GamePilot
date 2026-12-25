(* Wild_target on parts of the Switch seed table: an Unown target is the middle
   of a run of advances that give one PID, a wide run worth a longer wait; any
   other species keeps the shiny with the least waits. *)

open OUnit2
open Matchers
open Frlg_rng

let get = function Ok v -> v | Error e -> assert_failure e
let some = function Some v -> v | None -> assert_failure "expected a value"
let tid_xor_sid = 15287 lxor 51290
let min_advance = 900
let max_advance = 4000
let asset name = Yojson.Safe.from_file ("../../assets/" ^ name)

(* The table's rows with a delay in [from_ms, to_ms], as (delay, seed). *)
let rows ~from_ms ~to_ms =
  let db =
    get (Seeds_database.of_json (asset "rng_seeds_switch_fr_eng.json"))
  in
  let column =
    List.find
      (fun (c : Seeds_database.column) -> c.name = "Mono / Help / A")
      db.columns
  in
  List.combine (Array.to_list db.delays) (Array.to_list column.seeds)
  |> List.filter (fun (delay, _) -> delay >= from_ms && delay <= to_ms)

let slots location =
  let db =
    get (Encounters_database.of_json (asset "encounter_slots_firered.json"))
  in
  some (Encounters_database.slots db ~kind:"grass" ~location)

let chamber name = slots ("tanoby_ruins_" ^ name ^ "_chamber")

let find ?exclude_targets rows slots species =
  Wild_target.find ?exclude_targets Rng_timings.switch
    ~delays:(Array.of_list (List.map fst rows))
    ~seeds:(Array.of_list (List.map snd rows))
    slots ~species ~tid_xor_sid ~min_advance ~max_advance

(* The rule for every species but Unown, worked out apart from Wild_target: each
   row's first shiny with its waits, the least total of the rows. *)
let least_waits ?(exclude = []) rows slots species =
  let total (delay, seed) (st : Rng_state.t) =
    let e = Wild_encounter.pokemon_of_state st slots ~super_rod:false in
    if
      List.mem (seed, st.advance) exclude
      || (not
            (Wild_encounter.species_matches ~observed:species
               ~candidate:e.species))
      || Pokemon_generation.shiny_type_of_pid e.pokemon.pid ~tid_xor_sid
         = Normal
    then None
    else
      Rng_timings.sweet_scent Rng_timings.switch ~seed_delay_ms:delay
        ~advances:st.advance ~use_teachy_tv:false Rng_timings.no_calibrations
      |> Result.to_option
      |> Option.map (fun t ->
             (Rng_timings.total_delay_ms t, (seed, st.advance)))
  in
  let rec first row (st : Rng_state.t) =
    if st.advance > max_advance then None
    else
      match total row st with
      | Some hit -> Some hit
      | None -> first row (Rng_state.next st)
  in
  let sooner best hit = if fst hit < fst best then hit else best in
  let hits =
    List.filter_map
      (fun ((_, seed) as row) ->
        first row (Rng_state.of_seed ~seed ~advance:min_advance Method1))
      rows
  in
  match hits with
  | [] -> None
  | hit :: rest -> Some (snd (List.fold_left sooner hit rest))

let aim (t : Wild_target.t) = (t.seed, t.advance)

let printer = function
  | None -> "none"
  | Some (seed, advance) -> Printf.sprintf "seed %04X advance %d" seed advance

let aims_at expected = equal_to ~printer expected

(* Holds a single shiny (?) at 47 s and a run of 28 (A) at 59 s. *)
let monean_rows () = rows ~from_ms:35100 ~to_ms:35900
let single = (0x4ADF, 1717)
let wide_middle = (0x7458, 3009)

let species_of slots =
  Array.to_list slots
  |> List.map (fun (s : Wild_encounter.slot) -> s.species)
  |> List.sort_uniq String.compare

let ordinary_locations = [ "route_10"; "mt_moon_b1f"; "victory_road_2f" ]

let unchanged location =
  location ^ ": every species keeps the least waits, an excluded one too"
  >:: fun _ ->
  let rows = rows ~from_ms:0 ~to_ms:31500 and slots = slots location in
  let check species =
    let soonest = least_waits rows slots species in
    assert_that (Option.map aim (find rows slots species)) (aims_at soonest);
    let exclude = Option.to_list soonest in
    assert_that
      (Option.map aim (find ~exclude_targets:exclude rows slots species))
      (aims_at (least_waits ~exclude rows slots species));
    List.length exclude
  in
  let found = List.map check (species_of slots) in
  assert_bool "a target was compared" (List.mem 1 found)

let tests =
  [
    ( "a wide run beats a sooner single, aimed at its middle" >:: fun _ ->
      let rows = monean_rows () and slots = chamber "monean" in
      assert_that (least_waits rows slots "unown") (aims_at (Some single));
      assert_that
        (Option.map aim (find rows slots "unown"))
        (aims_at (Some wide_middle)) );
    ( "a letter with only a single shiny still gets it" >:: fun _ ->
      assert_that
        (Option.map aim (find (monean_rows ()) (chamber "monean") "unown-?"))
        (aims_at (Some single)) );
    ( "a run with holes is aimed at one of its own advances" >:: fun _ ->
      let rows = rows ~from_ms:31600 ~to_ms:31650 in
      let t = some (find rows (chamber "weepth") "unown-i") in
      let pid advance =
        let state = Rng_state.of_seed ~seed:t.seed ~advance Method1 in
        (Wild_encounter.pokemon_of_state state (chamber "weepth")
           ~super_rod:false)
          .pokemon
          .pid
      in
      assert_that (Some (aim t)) (aims_at (Some (0x9C28, 2435)));
      assert_that (pid t.advance) (equal_to (pid 2431));
      assert_that (pid 2433 = pid 2431) (equal_to false) );
    ( "an excluded target takes its run with it" >:: fun _ ->
      let slots = chamber "monean" in
      let t =
        some
          (find ~exclude_targets:[ wide_middle ] (monean_rows ()) slots "unown")
      in
      let missed =
        Wild_encounter.pokemon_of_state
          (Rng_state.of_seed ~seed:(fst wide_middle) ~advance:(snd wide_middle)
             Method1)
          slots ~super_rod:false
      in
      assert_that
        (t.encounter.pokemon.pid = missed.pokemon.pid)
        (equal_to false) );
  ]
  @ List.map unchanged ordinary_locations

let () = run_test_tt_main ("wild_target runs" >::: tests)
