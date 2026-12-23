(* Door_walk on a fake console: a 2F where the player starts below the Trade
   Center's door and the stairs warp at x = 1 of row 6, and a 1F whose column
   reads 1 to 6 and moves a tile per east or west tap; [drop] taps are lost
   (the console drops a tap now and then). *)

open OUnit2
open Matchers
module DW = Frlg_link_trade.Door_walk
module D = Grid_geometry.Direction

type fake = {
  mutable floor : [ `Up | `Down | `Out ];
  mutable x : int;
  mutable y : int;
  mutable drop : int;
  mutable outs : int;
}

let step f (d : D.t) =
  match (f.floor, d) with
  | `Up, South -> f.y <- min 6 (f.y + 1)
  | `Up, West when f.y = 6 && f.x = 2 ->
      f.floor <- `Down;
      f.x <- 2
  | `Up, West -> f.x <- f.x - 1
  | `Down, East -> f.x <- f.x + 1
  | `Down, West -> f.x <- max 2 (f.x - 1)
  | _ -> ()

let fake_steps f : DW.game_steps =
  {
    read_upstairs = (fun () -> if f.floor = `Up then Some f.x else None);
    read_downstairs =
      (fun () -> if f.floor = `Down && f.x <= 6 then Some f.x else None);
    tap = (fun d -> if f.drop > 0 then f.drop <- f.drop - 1 else step f d);
    walk_out =
      (fun () ->
        if f.floor = `Down && f.x = 7 then (
          f.floor <- `Out;
          f.outs <- f.outs + 1;
          Ok ())
        else Error (Printf.sprintf "not at the door: x = %d" f.x));
    log = ignore;
  }

let make ?(drop = 0) () = { floor = `Up; x = 9; y = 4; drop; outs = 0 }

let test_walks_out _ =
  let f = make () in
  assert_that (DW.walk (fake_steps f)) is_ok;
  assert_that f.outs (equal_to ~printer:string_of_int 1)

let test_dropped_tap_recovered _ =
  let f = make ~drop:1 () in
  f.y <- 5;
  assert_that (DW.walk (fake_steps f)) is_ok

let test_no_upstairs_column _ =
  let f = make () in
  f.floor <- `Down;
  assert_that
    (DW.walk (fake_steps f))
    (is_error_and_holds (contains_substring "2F column"))

let () =
  run_test_tt_main
    ("Door_walk"
    >::: [
           "walks out" >:: test_walks_out;
           "a dropped tap on the stairs' row" >:: test_dropped_tap_recovered;
           "no 2F column" >:: test_no_upstairs_column;
         ])
