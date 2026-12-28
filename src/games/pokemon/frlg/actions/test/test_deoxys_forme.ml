(* Which Deoxys a static_rng miss is searched as: each game's own forme. The
   misses are 13 Lv 30 Deoxys caught in LeafGreen on console A. *)

open OUnit2
open Matchers
open Frlg_actions
module B = Frlg_rng.Base_stats

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let plan ?game species =
  let options =
    Option.fold ~none:Run_options.none
      ~some:(Run_options.set Run_options.none "game")
      game
  in
  Result.get_ok
    (Static_rng.decode ~options
       ~fallback:{ tid = Some 1; sid = Some 2 }
       (obj
          (Printf.sprintf {|{"species": "%s", "frame_model": "switch"}|} species)))

let searched_as ?game species expected _ =
  assert_that (plan ?game species).stats_species
    (equal_to ~printer:Fun.id expected)

type miss = {
  aimed : int * int * int;  (** The seed, its table time in ms, the advance. *)
  nature : string;
  read : int * int * int * int * int * int;
      (** HP, Attack, Defense, Sp. Atk, Sp. Def, Speed. *)
}

let misses =
  [
    {
      aimed = (0x5969, 31041, 1213);
      nature = "Rash";
      read = (71, 47, 110, 51, 96, 61);
    };
    {
      aimed = (0xDAA9, 31772, 1287);
      nature = "Careful";
      read = (77, 53, 109, 50, 121, 68);
    };
    {
      aimed = (0xCB10, 31125, 1449);
      nature = "Adamant";
      read = (74, 58, 106, 44, 106, 60);
    };
    {
      aimed = (0xDA79, 32174, 1325);
      nature = "Mild";
      read = (78, 50, 94, 61, 103, 59);
    };
    {
      aimed = (0x4D0D, 32256, 1329);
      nature = "Impish";
      read = (75, 55, 119, 50, 104, 62);
    };
    {
      aimed = (0x9521, 32459, 1311);
      nature = "Impish";
      read = (71, 54, 117, 47, 102, 68);
    };
    {
      aimed = (0x1C83, 32774, 1292);
      nature = "Bashful";
      read = (74, 50, 107, 51, 107, 64);
    };
    {
      aimed = (0x8343, 32523, 1381);
      nature = "Adamant";
      read = (72, 56, 104, 47, 104, 62);
    };
    {
      aimed = (0x846E, 33322, 1312);
      nature = "Rash";
      read = (71, 48, 101, 56, 94, 64);
    };
    {
      aimed = (0x3B67, 32723, 1387);
      nature = "Quiet";
      read = (77, 47, 102, 55, 104, 54);
    };
    {
      aimed = (0xF36E, 35270, 1233);
      nature = "Timid";
      read = (77, 47, 104, 49, 103, 68);
    };
    {
      aimed = (0xC4C8, 34038, 1423);
      nature = "Brave";
      read = (75, 55, 105, 50, 108, 60);
    };
    {
      aimed = (0x9D08, 33155, 1531);
      nature = "Adamant";
      read = (73, 51, 110, 46, 105, 64);
    };
  ]

let observation { nature; read = hp, atk, def, spa, spd, spe; _ } :
    Frlg_rng.Rng_miss_search.observation =
  {
    nature = B.nature_of_name nature;
    gender = Genderless;
    level = 30;
    stats = Some { hp; atk; def; spa; spd; spe };
  }

let hits (plan : Static_rng.plan) miss =
  let seed, delay_ms, advance = miss.aimed in
  let search =
    Rng_miss_searcher.load ~species:plan.stats_species ~encounter:Method1
      { seeds = plan.seeds; seed_shift = 0; seed; delay_ms; advance }
    |> Result.get_ok
  in
  Rng_miss_searcher.search search
    ~advances_radius:Frlg_rng.Rolling_calibrator.advances_radius
    (observation miss)

(* How far from its aim each hit is: rows of the seed table, advances. *)
let landed plan miss =
  List.map
    (fun (h : Frlg_rng.Rng_miss_search.hit) ->
      (h.seed_delta_frames, h.advance_delta))
    (hits plan miss)

let show = [%show: (int * int) list list]

let leafgreen_misses_land_together _ =
  assert_that
    (List.map (landed (plan ~game:"leafgreen" "deoxys")) misses)
    (equal_to ~printer:show
       [
         [ (-1, 455) ];
         [ (-1, 455) ];
         [ (0, 453) ];
         [ (0, 453) ];
         [ (0, 454) ];
         [ (0, 453) ];
         [ (0, 452) ];
         [ (-1, 456) ];
         [ (0, 454) ];
         [ (-1, 454) ];
         [ (0, 453) ];
         [ (-1, 455) ];
         [ (-1, 453) ];
       ])

let firered_stats_match_none _ =
  assert_that
    (List.map
       (landed
          {
            (plan ~game:"leafgreen" "deoxys") with
            stats_species = "deoxys-attack";
          })
       misses)
    (equal_to ~printer:show (List.map (fun _ -> []) misses))

(* The first miss through the hunt's own calibration: the in-game offset the
   next attempt aims with, or none when no state fits. *)
let next_offset (plan : Static_rng.plan) =
  let miss = List.hd misses in
  let seed, table_delay_ms, advance = miss.aimed in
  let aimed = Result.get_ok (Static_rng.target plan) in
  let _, estimate =
    Static_rng.calibrate_miss ~log:ignore ~persistence:None plan ~label:"test"
      ~slot:1
      ~target:
        (Static_targets.rng_target ~log:ignore ~species:plan.species
           ~chipper:None
           { aimed with seed; table_delay_ms; advance })
      ~calibrator:Frlg_rng.Rolling_calibrator.empty ~used_boot_offset_ms:0
      ~used_ingame_offset:0 ~used_csf_offset:0.
      { species = Some "deoxys"; observation = observation miss }
  in
  Option.map
    (fun (e : Frlg_rng.Rolling_calibrator.estimate) -> e.ingame_offset)
    estimate

let hunt_corrects_its_aim ~game expected _ =
  assert_that
    (next_offset (plan ~game "deoxys"))
    (equal_to ~printer:[%show: int option] expected)

let () =
  run_test_tt_main
    ("deoxys_forme"
    >::: [
           "LeafGreen's is Defense Forme"
           >:: searched_as ~game:"leafgreen" "deoxys" "deoxys-defense";
           "FireRed's is Attack Forme"
           >:: searched_as ~game:"firered" "deoxys" "deoxys-attack";
           "no game named is FireRed" >:: searched_as "deoxys" "deoxys-attack";
           "another species is itself"
           >:: searched_as ~game:"leafgreen" "lugia" "lugia";
           "LeafGreen's misses all land about 454 advances late"
           >:: leafgreen_misses_land_together;
           "no miss fits FireRed's forme" >:: firered_stats_match_none;
           "a LeafGreen hunt's miss moves its aim"
           >:: hunt_corrects_its_aim ~game:"leafgreen" (Some (-455));
           "searched as FireRed's it moves nothing"
           >:: hunt_corrects_its_aim ~game:"firered" None;
         ])
