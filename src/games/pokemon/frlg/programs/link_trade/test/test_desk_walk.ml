(* Desk_walk on fake game steps: a room-leg runner that records each
   (facing, legs) batch, a text box shown or not on arrival, a scene clearer
   that counts calls, and a column read that moves one tile per east/west tap
   (unless [stuck]). Checks tutorial handling, post-tutorial facing, error
   propagation, column correction, and [settle]. *)

open OUnit2
open Matchers
open Frlg_link_trade
module D = Grid_geometry.Direction
module RL = Frlg_actions.Room_legs

type fake = {
  mutable walks : (D.t * RL.leg list) list;
  mutable scenes : int;
  mutable taps : D.t list;
  mutable x : int option;
}

let fake_game_steps ?(stuck = false) ?(walk_result = Ok ())
    ?(scene_result = Ok ()) ~tutorial ~x () =
  let f = { walks = []; scenes = 0; taps = []; x } in
  let steps : Desk_walk.game_steps =
    {
      walk_legs =
        (fun ~facing legs ->
          f.walks <- f.walks @ [ (facing, legs) ];
          walk_result);
      dialog_up = (fun () -> tutorial);
      clear_scene =
        (fun () ->
          f.scenes <- f.scenes + 1;
          scene_result);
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

let dir_printer ds = String.concat "," (List.map D.name ds)
let warp_name = function RL.No_warp -> "" | Fade -> ":fade" | Dim -> ":dim"

let leg_string (l : RL.leg) =
  Printf.sprintf "%s*%d%s" (D.name l.direction) l.tiles (warp_name l.warp)

let walks_printer ws =
  String.concat " ; "
    (List.map
       (fun (facing, legs) ->
         Printf.sprintf "%s:[%s]" (D.name facing)
           (String.concat "," (List.map leg_string legs)))
       ws)

let test_return_visit _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 10) () in
  assert_that (Desk_walk.walk steps ~facing:South) is_ok;
  assert_that f.scenes (equal_to ~printer:string_of_int 0);
  assert_that f.walks
    (equal_to ~printer:walks_printer
       [ (South, Desk_walk.entry_legs); (West, Desk_walk.approach_legs) ]);
  assert_that f.taps (equal_to ~printer:dir_printer [ North ])

let test_first_visit _ =
  let f, steps = fake_game_steps ~tutorial:true ~x:(Some 10) () in
  assert_that (Desk_walk.walk steps ~facing:South) is_ok;
  assert_that f.scenes (equal_to ~printer:string_of_int 1);
  assert_that f.walks
    (equal_to ~printer:walks_printer
       [ (South, Desk_walk.entry_legs); (North, Desk_walk.approach_legs) ])

let test_entry_failure _ =
  let f, steps =
    fake_game_steps ~walk_result:(Error "no fade") ~tutorial:true ~x:(Some 10)
      ()
  in
  assert_that
    (Desk_walk.walk steps ~facing:South)
    (is_error_and_holds (equal_to ~printer:Fun.id "no fade"));
  assert_that f.scenes (equal_to ~printer:string_of_int 0);
  assert_that f.walks
    (equal_to ~printer:walks_printer [ (South, Desk_walk.entry_legs) ])

let test_tutorial_failure _ =
  let f, steps =
    fake_game_steps ~scene_result:(Error "not settled") ~tutorial:true
      ~x:(Some 10) ()
  in
  assert_that
    (Desk_walk.walk steps ~facing:South)
    (is_error_and_holds (equal_to ~printer:Fun.id "not settled"));
  assert_that f.scenes (equal_to ~printer:string_of_int 1);
  assert_that f.walks
    (equal_to ~printer:walks_printer [ (South, Desk_walk.entry_legs) ])

let test_column_fix_east _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 9) () in
  assert_that (Desk_walk.walk steps ~facing:South) is_ok;
  assert_that f.taps (equal_to ~printer:dir_printer [ East; North ])

let test_column_fix_west _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 12) () in
  assert_that (Desk_walk.walk steps ~facing:South) is_ok;
  assert_that f.taps (equal_to ~printer:dir_printer [ West; West; North ])

let test_column_unread _ =
  let _, steps = fake_game_steps ~tutorial:false ~x:None () in
  assert_that (Desk_walk.walk steps ~facing:South) is_error

let test_column_stuck _ =
  let f, steps = fake_game_steps ~stuck:true ~tutorial:false ~x:(Some 11) () in
  assert_that (Desk_walk.walk steps ~facing:South) is_error;
  assert_that (List.length f.taps)
    (equal_to ~printer:string_of_int Desk_walk.max_column_taps)

let test_settle _ =
  let f, steps = fake_game_steps ~tutorial:false ~x:(Some 9) () in
  assert_that (Desk_walk.settle steps) is_ok;
  assert_that f.walks (equal_to ~printer:walks_printer []);
  assert_that f.taps (equal_to ~printer:dir_printer [ North; East; North ])

let () =
  run_test_tt_main
    ("Desk walk"
    >::: [
           "return visit: no tutorial" >:: test_return_visit;
           "first visit: clears tutorial" >:: test_first_visit;
           "entry failure stops early" >:: test_entry_failure;
           "tutorial failure stops early" >:: test_tutorial_failure;
           "column 9: one tap east" >:: test_column_fix_east;
           "column 12: two taps west" >:: test_column_fix_west;
           "column unread fails" >:: test_column_unread;
           "column stuck fails after the taps" >:: test_column_stuck;
           "settle wakes screen and fixes column" >:: test_settle;
         ])
