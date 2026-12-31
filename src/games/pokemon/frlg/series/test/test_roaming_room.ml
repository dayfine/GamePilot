(* The party room the pre-flight judges for the roaming RNG's chain: only the
   checkpoints between --from and --to, and a hunt that parks on a shiny holds
   a slot while it runs but keeps none. No checkpoint trains the catch's
   Haunter (frlg.roamer_catcher does): it takes no slot, and the pre-flight
   checks it from the chain's start. *)

open OUnit2
open Matchers
open Frlg_series
module Pr = Frlg_checkpoints.Party_room

let plan_dir =
  Result.get_ok
    (Repo_io.Repo_files.require
       "src/games/pokemon/frlg/programs/rng/roaming/plans")

let room ?to_id from_id =
  match
    Preflight_command.chain_plans ~options:Run_options.none ~plan_dir ~from_id
      ~to_id ()
  with
  | Error e -> assert_failure e
  | Ok plans -> (
      match Pr.chain_need plans with
      | Ok need -> need
      | Error e -> assert_failure e)

let int = equal_to ~printer:string_of_int

let tests =
  [
    ( "the hunt alone needs one free slot" >:: fun _ ->
      assert_that
        (Pr.free_needed (room ~to_id:"01-roaming-rng" "01-roaming-rng"))
        (int 1) );
    ( "--to bounds the chain" >:: fun _ ->
      assert_that
        (List.map snd (room ~to_id:"01-roaming-rng" "01-roaming-rng").joins)
        (elements_are [ equal_to "01-roaming-rng" ]) );
    ( "the whole chain: the caught Raikou stays, the hunt's does not"
    >:: fun _ -> assert_that (Pr.free_needed (room "01-roaming-rng")) (int 1) );
    ( "no slot for Haunter: no checkpoint trains it" >:: fun _ ->
      assert_that
        (List.map fst (room "00-celio-west").joins)
        (each (not_ (equal_to "haunter"))) );
    ( "the catch alone: one" >:: fun _ ->
      assert_that (Pr.free_needed (room "02-roamer-catch")) (int 1) );
    ( "the chip alone: none, it catches nothing" >:: fun _ ->
      assert_that
        (Pr.free_needed (room ~to_id:"01a-roamer-chip" "01a-roamer-chip"))
        (int 0) );
    ( "from the first checkpoint, the catch's catcher is checked" >:: fun _ ->
      match
        Result.bind
          (Preflight_command.chain_plans ~options:Run_options.none ~plan_dir
             ~from_id:"00-celio-west" ~to_id:None ())
          Frlg_checkpoints.Preflight.catchers
      with
      | Error e -> assert_failure e
      | Ok needs ->
          assert_that
            (List.map Frlg_checkpoints.Preflight.describe needs)
            (elements_are
               [
                 equal_to
                   "haunter at Lv 100 or more knowing mean-look, night-shade, \
                    hypnosis (roamer_catch)";
               ]) );
  ]

let () = run_test_tt_main ("roaming_room" >::: tests)
