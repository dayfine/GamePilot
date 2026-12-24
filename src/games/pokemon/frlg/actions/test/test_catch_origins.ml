(* Catch_origins: the log lines saying what a miss's catch was generated from,
   for one state, for several, and for none. *)

open OUnit2
open Matchers
open Frlg_actions
module Refine = Frlg_rng.Rng_miss_refine

let slots =
  [|
    {
      Frlg_rng.Wild_encounter.species = "chansey";
      min_level = 23;
      max_level = 23;
    };
  |]

let search =
  let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
  Option.get (Frlg_rng.Base_stats.find db "chansey")

let hit advance : Frlg_rng.Rng_miss_search.hit =
  {
    seed_index = 0;
    seed = 0x1E44;
    delay_ms = 0;
    advance;
    pid = 0l;
    seed_delta_frames = 0;
    delay_delta_ms = 0;
    advance_delta = 0;
  }

(* Chansey in every slot, read with no stats: each method shows the reading. *)
let origins ?(stats = false) advances =
  let state = Frlg_rng.Rng_state.of_seed ~seed:0x1E44 ~advance:1705 Method2 in
  let e =
    Frlg_rng.Wild_encounter.pokemon_of_state state slots ~super_rod:false
  in
  let shown =
    Frlg_rng.Base_stats.compute_stats ~base:search.base ~nature:e.pokemon.nature
      ~ivs:e.pokemon.ivs ~level:e.level
  in
  Refine.origins
    (Wild { slots; super_rod = false })
    ~base_stats:search
    {
      nature = Some e.pokemon.nature;
      gender = Unknown;
      level = e.level;
      stats = (if stats then Some shown else None);
    }
    (List.map hit advances)

let methods = List.map (fun (o : Refine.origin) -> o.rng_method)
let count = equal_to ~printer:string_of_int
let lines = Catch_origins.describe ~species:"chansey"

let no_waits : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 0;
    csf_delay_ms = 0;
    recap_delay_ms = 0;
    teachy_delay_ms = 0;
    ingame_delay_ms = 0;
  }

let plan =
  Result.get_ok
    (Wild_rng_plan.decode
       [
         ("species", `String "ekans");
         ("location", `String "route_10");
         ("tid", `Int 12345);
         ("sid", `Int 54321);
         ("frame_model", `String "switch");
       ])

(* The first advance after the target's whose Route 10 grass foe is an ekans
   ([ekans]), or is not, with that foe. *)
let foe_near (tgt : Rng_calibrated_steps.rng_target) ~ekans =
  let slots = Result.get_ok (Wild_rng_plan.slots plan) in
  let foe advance =
    Frlg_rng.Wild_encounter.pokemon_of_state
      (Frlg_rng.Rng_state.of_seed ~seed:tgt.seed ~advance Method1)
      slots ~super_rod:false
  in
  Seq.ints (tgt.advance + 1)
  |> Seq.map (fun advance -> (advance, foe advance))
  |> Seq.find (fun (_, (e : Frlg_rng.Wild_encounter.result)) ->
         e.species = "ekans" = ekans)
  |> Option.get

(* The lines a miss of this foe, its stats read, logs in calibration, and
   what the line of its own state says. *)
let calibration_log ~ekans =
  let t = Result.get_ok (Wild_rng_plan.target plan) in
  let target : Rng_calibrated_steps.rng_target =
    {
      seed = t.seed;
      table_delay_ms = t.table_delay_ms;
      advance = t.advance;
      timings = no_waits;
      description = "";
      adapt_policy = Fun.id;
    }
  in
  let advance, foe = foe_near target ~ekans in
  let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
  let base = Option.get (Frlg_rng.Base_stats.find db foe.species) in
  let stats =
    Frlg_rng.Base_stats.compute_stats ~base:base.base ~nature:foe.pokemon.nature
      ~ivs:foe.pokemon.ivs ~level:foe.level
  in
  let logged = ref [] in
  ignore
    (Wild_rng_steps.calibrate_wild_miss
       ~log:(fun line -> logged := line :: !logged)
       plan ~is_switch:true ~label:"Wild RNG (attempt 1/1)" ~slot:1 ~target
       ~calibrator:Frlg_rng.Rolling_calibrator.empty ~used_boot_offset_ms:0
       ~used_ingame_offset:0 ~used_csf_offset:0.0
       {
         species = Some foe.species;
         observation =
           {
             nature = Some foe.pokemon.nature;
             gender = Unknown;
             level = foe.level;
             stats = Some stats;
           };
       }
      : Frlg_rng.Rolling_calibrator.t
        * Frlg_rng.Rolling_calibrator.estimate option);
  ( String.concat "\n" (List.rev !logged),
    Printf.sprintf "seed %04X, advance %d, Method 1: PID %08X" t.seed advance
      foe.pokemon.pid )

let suite =
  "catch_origins"
  >::: [
         ( "a wild state counts once for each method that shows the reading"
         >:: fun _ ->
           assert_that
             (methods (origins [ 1705 ]))
             (equal_to [ Frlg_rng.Rng_state.Method1; Method2; Method4 ]) );
         ( "the stats keep the method that has them" >:: fun _ ->
           assert_that
             (List.mem Frlg_rng.Rng_state.Method2
                (methods (origins ~stats:true [ 1705 ])))
             (equal_to ~printer:string_of_bool true) );
         ( "one origin: its seed, advance and method on one line" >:: fun _ ->
           assert_that
             (lines [ List.hd (origins [ 1705 ]) ])
             (elements_are
                [
                  contains_substring
                    "was generated from seed 1E44, advance 1705, Method 1";
                ]) );
         ( "several origins with other IVs: a line for each" >:: fun _ ->
           let got = lines (origins [ 1705 ]) in
           assert_that (List.length got) (count 4);
           assert_that (List.hd got)
             (contains_substring "3 candidates, its IVs are NOT certain");
           assert_that (List.nth got 3)
             (contains_substring "candidate 3/3: seed 1E44") );
         ( "several origins with the same IVs say so" >:: fun _ ->
           let o = List.hd (origins [ 1705 ]) in
           assert_that
             (List.hd (lines [ o; o ]))
             (contains_substring "all with the same IVs") );
         ( "a calibrated miss of the target's species logs its origin"
         >:: fun _ ->
           let logged, origin = calibration_log ~ekans:true in
           assert_that logged (contains_substring "the caught ekans");
           assert_that logged (contains_substring origin) );
         ( "a miss of another species logs none" >:: fun _ ->
           let logged, _ = calibration_log ~ekans:false in
           assert_that logged (not_ (contains_substring "the caught")) );
         ( "no origin: the IVs are not known" >:: fun _ ->
           assert_that (lines [])
             (elements_are [ contains_substring "its IVs are not known" ]) );
       ]

let () = run_test_tt_main suite
