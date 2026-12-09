(* Sv_walk.Mart_purchase, the fork's Mass Purchase: the fork's quantity
   presses (up to 500 from 1, above from 999); a purchase's presses in order
   with the fork's timings, from the clerk's prompt to the five B; the cursor
   moved down and back up between rows; a full bag's skip; a bonus item's
   extra A; and the overworld after a row's A failing the purchase.

   Fakes: [fake_game_steps] records each press as "<button> <hold>/<release>"
   and each wait as "wait <ms>", and answers each watch from a script (one
   answer per watch, [None] after). *)

open OUnit2
open Matchers
module P = Sv_walk.Mart_purchase
module Order = Sv_rules.Mart_order

let button_name : Wire.button -> string = function
  | A -> "A"
  | B -> "B"
  | Up -> "Up"
  | Down -> "Down"
  | Left -> "Left"
  | Right -> "Right"
  | _ -> "other"

let fake_game_steps watches =
  let seen = ref [] and left = ref watches in
  let record s = seen := s :: !seen in
  let steps : P.game_steps =
    {
      press =
        (fun b ~hold_ms ~release_ms ->
          record (Printf.sprintf "%s %d/%d" (button_name b) hold_ms release_ms));
      watch =
        (fun ~timeout_ms:_ ->
          match !left with
          | [] -> None
          | w :: rest ->
              left := rest;
              w);
      wait = (fun ms -> record (Printf.sprintf "wait %d" ms));
      log = ignore;
      failed = (fun kind message -> Engine_run.Failure.cause kind message);
    }
  in
  (steps, fun () -> List.rev !seen)

let buy row item quantity price = { Order.row; item; quantity; price }
let order buys = { Order.badges = 3; budget = None; buys }
let lines = equal_to ~printer:(String.concat "\n")
let times n s = List.init n (fun _ -> s)

let presses_are n want _ =
  assert_that
    (List.map
       (fun (b, count) -> Printf.sprintf "%s x%d" (button_name b) count)
       (P.quantity_presses n))
    (equal_to ~printer:(String.concat ", ") want)

(* One line bought with no bonus: the row's A, its watch, the quantity, the
   three A's and the purchase's watch. *)
let bought quantity_taps =
  [ "A 160/840"; "wait 50" ] @ quantity_taps
  @ [ "A 160/1000"; "A 160/1840"; "A 160/840"; "wait 50" ]

let open_list = [ "A 160/840"; "wait 1500" ]
let leave = times 5 "B 160/840"

let tests =
  [
    "quantity 1: no presses" >:: presses_are 1 [];
    "quantity 13: one RIGHT, two UP" >:: presses_are 13 [ "Right x1"; "Up x2" ];
    "quantity 500: 49 RIGHT, 9 UP" >:: presses_are 500 [ "Right x49"; "Up x9" ];
    "quantity 501: from 999, 50 LEFT then 8 DOWN"
    >:: presses_are 501 [ "Left x50"; "Down x8" ];
    "quantity 999: one LEFT" >:: presses_are 999 [ "Left x1" ];
    ( "two lines: down to each row, then back up, and the five B" >:: fun _ ->
      let steps, seen = fake_game_steps [] in
      let result =
        P.run steps
          (order [ buy 6 "antidote" 5 200; buy 1 "super-potion" 10 700 ])
      in
      assert_that result is_ok;
      assert_that (seen ())
        (lines
           (open_list @ times 6 "Down 160/840"
           @ bought (times 4 "Up 160/80")
           @ times 5 "Up 160/840"
           @ bought (times 9 "Up 160/80")
           @ leave)) );
    ( "a full bag: B, and the line is skipped" >:: fun _ ->
      let steps, seen = fake_game_steps [ Some P.Dialog ] in
      assert_that (P.run steps (order [ buy 0 "potion" 2 200 ])) is_ok;
      assert_that (seen ())
        (lines (open_list @ [ "A 160/840"; "wait 50"; "B 160/840" ] @ leave)) );
    ( "a bonus item: one more A" >:: fun _ ->
      let steps, seen = fake_game_steps [ None; Some P.Dialog ] in
      assert_that (P.run steps (order [ buy 2 "poke-ball" 10 200 ])) is_ok;
      assert_that (seen ())
        (lines
           (open_list @ times 2 "Down 160/840"
           @ bought (times 9 "Up 160/80")
           @ [ "A 160/840" ] @ leave)) );
    ( "the overworld after a row's A fails, without the B's" >:: fun _ ->
      let steps, seen = fake_game_steps [ Some P.Overworld ] in
      assert_that
        (Result.map_error
           (fun (c : Engine_run.Failure.cause) -> c.code)
           (P.run steps (order [ buy 0 "potion" 1 200 ])))
        (is_error_and_holds (equal_to ~printer:Fun.id "mart_in_overworld"));
      assert_that (seen ()) (lines (open_list @ [ "A 160/840"; "wait 50" ])) );
  ]

let () = run_test_tt_main ("sv mart purchase" >::: tests)
