(* Desk_walk: its three plans decode as FireRed plans the checkpoint runner
   takes, and the walk's choices on fake game steps (a plan runner that only
   records the plans' ids, a text box shown or not on arrival, a column read
   that moves one tile per tap toward the desk): the tutorial only on a first
   visit, taps toward x = 10 until it reads 10, then one north, and the
   failures when the column does not read or does not reach 10. *)

open OUnit2
open Matchers
open Frlg_link_trade

let start : Desk_walk.start =
  { town_map = "FourIsland"; stand = { x = 18; y = 21 }; facing = South }

let decodes json =
  Result.bind
    (Frlg_checkpoints.Plan_file.decode ~source:"test" json)
    Frlg_checkpoints.Checkpoint_run.check_plan

let plan_id json =
  Yojson.Safe.Util.(json |> member "checkpoint" |> member "id" |> to_string)

type fake = {
  mutable plans : string list;
  mutable taps : Grid_geometry.Direction.t list;
  mutable x : int option;
}

(* A fake whose column moves one tile per east or west tap; [stuck]: taps
   do not move it. *)
let fake_game_steps ?(stuck = false) ~tutorial ~x () =
  let f = { plans = []; taps = []; x } in
  let steps : Desk_walk.game_steps =
    {
      run_plan =
        (fun json ->
          f.plans <- f.plans @ [ plan_id json ];
          Ok ());
      dialog_up = (fun () -> tutorial);
      read_column = (fun () -> f.x);
      tap =
        (fun d ->
          f.taps <- f.taps @ [ d ];
          if not stuck then
            f.x <-
              Option.map
                (fun x -> match d with East -> x + 1 | West -> x - 1 | _ -> x)
                f.x);
      log = ignore;
    }
  in
  (f, steps)

let dir_printer ds =
  String.concat "," (List.map Grid_geometry.Direction.name ds)

let test_plans_decode _ =
  assert_that (decodes (Desk_walk.entry_plan start)) is_ok;
  assert_that (decodes (Desk_walk.tutorial_plan start)) is_ok;
  assert_that (decodes (Desk_walk.approach_plan start ~row:6)) is_ok;
  assert_that (decodes (Desk_walk.approach_plan start ~row:4)) is_ok

let test_return_visit _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 10) () in
  assert_that (Desk_walk.walk steps start) is_ok;
  assert_that f.plans
    (equal_to ~printer:(String.concat ",")
       [ "link-trade-entry"; "link-trade-approach" ]);
  assert_that f.taps (equal_to ~printer:dir_printer [ North ])

let test_first_visit _ =
  let f, steps = fake_game_steps ~tutorial:true ~x:(Some 10) () in
  assert_that (Desk_walk.walk steps start) is_ok;
  assert_that f.plans
    (equal_to ~printer:(String.concat ",")
       [ "link-trade-entry"; "link-trade-tutorial"; "link-trade-approach" ])

let test_column_fix_east _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 9) () in
  assert_that (Desk_walk.walk steps start) is_ok;
  assert_that f.taps (equal_to ~printer:dir_printer [ East; North ])

let test_column_fix_west _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 12) () in
  assert_that (Desk_walk.walk steps start) is_ok;
  assert_that f.taps (equal_to ~printer:dir_printer [ West; West; North ])

let test_column_unread _ =
  let _, steps = fake_game_steps ~tutorial:false ~x:None () in
  assert_that (Desk_walk.walk steps start) is_error

let test_column_stuck _ =
  let f, steps = fake_game_steps ~stuck:true ~tutorial:false ~x:(Some 11) () in
  assert_that (Desk_walk.walk steps start) is_error;
  assert_that (List.length f.taps)
    (equal_to ~printer:string_of_int Desk_walk.max_column_taps)

let () =
  run_test_tt_main
    ("Desk walk"
    >::: [
           "plans decode" >:: test_plans_decode;
           "return visit: no tutorial" >:: test_return_visit;
           "first visit: the tutorial plan" >:: test_first_visit;
           "column 9: one tap east" >:: test_column_fix_east;
           "column 12: two taps west" >:: test_column_fix_west;
           "column unread fails" >:: test_column_unread;
           "column stuck fails after the taps" >:: test_column_stuck;
         ])
