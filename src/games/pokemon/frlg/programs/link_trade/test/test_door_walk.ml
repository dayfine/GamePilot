(* Door_walk on a fake console: a 2F where the player starts below the Trade
   Center's door and the stairs warp at x = 1 of row 6, and a 1F whose column
   reads 1 to 6 (as 2F's west end does too) and moves a tile per east or west
   tap; the taps numbered in [drops] are lost (the console drops a tap now and
   then). A tap another way than the player faces only turns. *)

open OUnit2
open Matchers
module DW = Frlg_link_trade.Door_walk
module D = Grid_geometry.Direction

type fake = {
  mutable floor : [ `Up | `Down | `Out ];
  mutable x : int;
  mutable y : int;
  mutable facing : D.t;
  mutable taps : int;
  drops : int list;
  mutable outs : int;
}

let step f (d : D.t) =
  match (f.floor, d) with
  | `Up, South -> f.y <- min 7 (f.y + 1)
  | `Up, North -> f.y <- max 4 (f.y - 1)
  | `Up, East -> f.x <- min 13 (f.x + 1)
  | `Up, West when f.y = 6 && f.x = 2 ->
      f.floor <- `Down;
      f.x <- 2
  | `Up, West -> f.x <- max 0 (f.x - 1)
  | `Down, East -> f.x <- f.x + 1
  | `Down, West -> f.x <- max 2 (f.x - 1)
  | _ -> ()

let tap f d =
  let dropped = List.mem f.taps f.drops in
  f.taps <- f.taps + 1;
  if not dropped then if f.facing = d then step f d else f.facing <- d

let rec west_to_stairs f taps =
  f.floor = `Down
  || taps > 0
     &&
     (tap f West;
      west_to_stairs f (taps - 1))

let fake_steps f : DW.game_steps =
  {
    read_upstairs =
      (fun () -> if f.floor = `Up && f.x >= 8 then Some f.x else None);
    read_downstairs =
      (fun () -> if f.floor <> `Out && f.x <= 6 then Some f.x else None);
    tap = tap f;
    west_to_stairs = west_to_stairs f;
    turn = (fun d -> f.facing <- d);
    walk_out =
      (fun () ->
        if f.floor = `Down && f.x = 7 then (
          f.floor <- `Out;
          f.outs <- f.outs + 1;
          Ok ())
        else Error (Printf.sprintf "not at the door: x = %d" f.x));
    log = ignore;
  }

let make ?(drops = []) () =
  { floor = `Up; x = 9; y = 4; facing = South; taps = 0; drops; outs = 0 }

let test_walks_out _ =
  let f = make () in
  assert_that (DW.walk (fake_steps f)) is_ok;
  assert_that f.outs (equal_to ~printer:string_of_int 1)

(* Each tap of the walk down lost in turn, then both taps south, and one of
   them again on the second try. *)
let test_dropped_taps_recovered _ =
  let taps_down = 12 in
  let second_try_south = 32 in
  List.init taps_down (fun n -> [ n ]) @ [ [ 0; 1 ]; [ 0; second_try_south ] ]
  |> List.iter (fun drops ->
         let f = make ~drops () in
         assert_that (DW.walk (fake_steps f)) is_ok;
         assert_that f.outs (equal_to ~printer:string_of_int 1))

let test_gives_up _ =
  let f = make ~drops:(List.init 200 Fun.id) () in
  assert_that
    (DW.walk (fake_steps f))
    (is_error_and_holds (contains_substring "stairs' fade"))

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
           "dropped taps on the way down" >:: test_dropped_taps_recovered;
           "every tap dropped" >:: test_gives_up;
           "no 2F column" >:: test_no_upstairs_column;
         ])
