(* The Unown hunt's letter: --options letter narrowing the target search in
   Monean Chamber (A and ?), and the letter of a caught one read from its
   Summary, on the shiny A caught on the Switch (seed 7458, advance 3009). *)

open OUnit2
open Matchers
open Frlg_actions
module R = Frlg_rng
module L = Frlg_rng.Unown_letter

type reading = Unown_catch.reading =
  | Letter of L.t
  | Letters_disagree of L.t list
  | Unknown of string

let get = function Ok v -> v | Error e -> assert_failure e
let some = function Some v -> v | None -> assert_failure "expected a value"
let text = equal_to ~printer:Fun.id
let letter s = some (L.of_string s)
let options l = Run_options.set Run_options.none "letter" l

let decode species location =
  Printf.sprintf
    {|{"species": "%s", "location": "%s", "tid": 15287, "sid": 51290,
       "frame_model": "switch"}|}
    species location
  |> Yojson.Safe.from_string |> Json_field.as_object "" |> get
  |> Wild_rng_plan.decode
  |> Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.detail)
  |> get

let monean () = decode "unown" "tanoby_ruins_monean_chamber"
let aimed l plan = Unown_hunt.aimed ~options:(options l) plan

let pokemon plan ~seed ~advance =
  let slots = get (Wild_rng_plan.slots plan) in
  R.Wild_encounter.pokemon_of_state
    (R.Rng_state.of_seed ~seed ~advance Method1)
    slots ~super_rod:false

(* What the Summary of the Pokémon at a state shows. *)
let summary (e : R.Wild_encounter.result) : R.Rng_miss_search.observation =
  let base = some (R.Base_stats.find (get (R.Base_stats.load ())) "unown") in
  let stats =
    R.Base_stats.compute_stats ~base:base.base ~nature:e.pokemon.nature
      ~ivs:e.pokemon.ivs ~level:e.level
  in
  {
    nature = Some e.pokemon.nature;
    gender = Genderless;
    level = e.level;
    stats = Some stats;
  }

let caught_seed = 0x7458
let caught_advance = 3009

(* The attempt's target, landed on [late] advances late. *)
let read_late plan ~late =
  let delays, seeds =
    get
      (Wild_rng_plan.seed_column_of ~seeds:plan.Wild_rng_plan.seeds
         ~seed_shift:0)
  in
  let row = some (List.find_index (( = ) caught_seed) (Array.to_list seeds)) in
  let target : Rng_miss_calibration.target =
    {
      seeds = plan.seeds;
      seed_shift = 0;
      seed = caught_seed;
      delay_ms = delays.(row);
      advance = caught_advance - late;
    }
  in
  pokemon plan ~seed:caught_seed ~advance:caught_advance
  |> summary
  |> Unown_catch.read plan target

let hit pid : R.Rng_miss_search.hit =
  {
    seed_index = 0;
    seed = 0;
    delay_ms = 0;
    advance = 0;
    pid = Int32.of_int pid;
    seed_delta_frames = 0;
    delay_delta_ms = 0;
    advance_delta = 0;
  }

let caught_a = 0x1BBAE850

(* Both halves flipped in the same bit: as shiny, another letter. *)
let shiny_other = caught_a lxor 0x00010001

(* Another letter, one half flipped above the bits a shiny leaves free. *)
let not_shiny = caught_a lxor 0x00110000
let tid_xor_sid = 15287 lxor 51290
let of_pids pids = Unown_catch.of_hits ~tid_xor_sid (List.map hit pids)
let reads r = equal_to ~printer:(Unown_catch.to_text ~plan:(monean ())) r

let option_tests =
  [
    ( "a letter's hunt targets a shiny of that letter" >:: fun _ ->
      let plan = get (aimed "?" (monean ())) in
      let target = get (Wild_rng_plan.target plan) in
      let e = pokemon plan ~seed:target.seed ~advance:target.advance in
      assert_that (L.to_string (L.of_pid e.pokemon.pid)) (text "?");
      assert_that (Capture_plan.target_name plan.capture.target) (text "unown")
    );
    ( "a letter the chamber does not have is refused" >:: fun _ ->
      assert_that
        (Result.map ignore (aimed "c" (monean ())))
        (is_error_and_holds
           (text
              "--options letter=c: tanoby_ruins_monean_chamber has no Unown C, \
               only A, ?")) );
    ( "Liptoo Chamber gives the C" >:: fun _ ->
      let plan = decode "unown" "tanoby_ruins_liptoo_chamber" in
      assert_that (get (aimed "c" plan)).species (text "unown-c") );
    ( "without the option, or for another species, the plan stays" >:: fun _ ->
      let plan = monean () and ekans = decode "ekans" "route_10" in
      assert_that
        (get (Unown_hunt.aimed ~options:Run_options.none plan)).species
        (text "unown");
      assert_that (get (aimed "c" ekans)).species (text "ekans") );
  ]

let catch_tests =
  [
    ( "the caught A reads as an A, on its target and 40 late" >:: fun _ ->
      let plan = monean () in
      assert_that (read_late plan ~late:0) (reads (Letter (letter "a")));
      assert_that (read_late plan ~late:40) (reads (Letter (letter "a"))) );
    ( "shiny candidates of two letters are not guessed between" >:: fun _ ->
      assert_that
        (of_pids [ caught_a; shiny_other ])
        (reads
           (Letters_disagree
              (List.sort compare [ L.of_pid caught_a; L.of_pid shiny_other ])))
    );
    ( "a candidate that is not shiny has no say" >:: fun _ ->
      assert_that
        (of_pids [ not_shiny; caught_a; caught_a ])
        (reads (Letter (letter "a")));
      assert_that (of_pids [ not_shiny ])
        (reads (Unknown "no shiny Unown near the target fits its summary")) );
    ( "a letter other than the one hunted is named" >:: fun _ ->
      let plan = get (aimed "?" (monean ())) in
      assert_that
        (Unown_catch.to_text ~plan (Letter (letter "a")))
        (text "the shiny Unown is the letter A, not the unown-? hunted") );
  ]

let () = run_test_tt_main ("unown hunt" >::: option_tests @ catch_tests)
