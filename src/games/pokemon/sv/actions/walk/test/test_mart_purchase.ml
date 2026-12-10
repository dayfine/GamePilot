(* Sv_walk.Mart_purchase, the fork's Mass Purchase: the fork's quantity
   presses (up to 500 from 1, above from 999); a purchase's presses in order
   with the fork's timings and the list's checks, from the clerk's menu to the
   five B; the cursor moved down and back up between rows; a full bag's skip;
   a bonus item's extra A; and the failures, none logging a purchase: the
   overworld after a row's A, and a Team Star bell's Yes/No taken for the
   clerk (no clerk's menu, or no list after its A, or none after paying).

   Fakes: [fake_game_steps] records each press as "<button> <hold>/<release>",
   each wait as "wait <ms>" and each list read as "list"; answers each watch
   from a script (one answer per watch, [None] after), the clerk's menu with
   [clerk] and the n-th list read with [list n]; keeps the log's lines. *)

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

let fake_game_steps ?(clerk = true) ?(list = fun _ -> Some 0) watches =
  let seen = ref [] and left = ref watches and logged = ref [] in
  let list_reads = ref 0 in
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
      clerk_on_buy = (fun () -> clerk);
      list_row =
        (fun ~timeout_ms:_ ->
          record "list";
          incr list_reads;
          list !list_reads);
      wait = (fun ms -> record (Printf.sprintf "wait %d" ms));
      log = (fun line -> logged := line :: !logged);
      failed = (fun kind message -> Engine_run.Failure.cause kind message);
    }
  in
  (steps, (fun () -> List.rev !seen), fun () -> List.rev !logged)

let buy row item quantity price = { Order.row; item; quantity; price }
let order buys = { Order.badges = 3; budget = None; buys }
let lines = equal_to ~printer:(String.concat "\n")
let times n s = List.init n (fun _ -> s)

let failure_code steps =
  Result.map_error
    (fun (c : Engine_run.Failure.cause) -> c.code)
    (P.run steps (order [ buy 1 "super-potion" 10 700 ]))

let code want = is_error_and_holds (equal_to ~printer:Fun.id want)

(* Only the order's own line: nothing bought, no bag full. *)
let no_purchase_logged =
  equal_to ~printer:(String.concat "\n")
    [ "Mart: mart (3 badges): 10 super-potion (row 1, $7000)" ]

let show_presses presses =
  String.concat ", "
    (List.map
       (fun (b, count) -> Printf.sprintf "%s x%d" (button_name b) count)
       presses)

let presses_are n want _ =
  assert_that (P.quantity_presses n) (equal_to ~printer:show_presses want)

(* One line bought with no bonus: the row's A, its watch, the quantity, the
   three A's, the purchase's watch and the list back. *)
let bought quantity_taps =
  [ "A 160/840"; "wait 50" ] @ quantity_taps
  @ [ "A 160/1000"; "A 160/1840"; "A 160/840"; "wait 50"; "list" ]

let open_list = [ "A 160/840"; "list" ]
let leave = times 5 "B 160/840"

let tests =
  [
    "quantity 1: no presses" >:: presses_are 1 [];
    "quantity 13: one RIGHT, two UP"
    >:: presses_are 13 [ (Wire.Right, 1); (Wire.Up, 2) ];
    "quantity 500: 49 RIGHT, 9 UP"
    >:: presses_are 500 [ (Wire.Right, 49); (Wire.Up, 9) ];
    "quantity 501: from 999, 50 LEFT then 8 DOWN"
    >:: presses_are 501 [ (Wire.Left, 50); (Wire.Down, 8) ];
    "quantity 999: one LEFT" >:: presses_are 999 [ (Wire.Left, 1) ];
    ( "two lines: down to each row, then back up, and the five B" >:: fun _ ->
      let steps, seen, _ = fake_game_steps [] in
      let result =
        P.run steps
          (order [ buy 6 "antidote" 5 200; buy 1 "super-potion" 10 700 ])
      in
      assert_that result is_ok;
      assert_that (seen ())
        (lines
           (open_list @ [ "list" ] @ times 6 "Down 160/840"
           @ bought (times 4 "Up 160/80")
           @ [ "list" ] @ times 5 "Up 160/840"
           @ bought (times 9 "Up 160/80")
           @ leave)) );
    ( "a full bag: B, and the line is skipped" >:: fun _ ->
      let steps, seen, _ = fake_game_steps [ Some P.Dialog ] in
      assert_that (P.run steps (order [ buy 0 "potion" 2 200 ])) is_ok;
      assert_that (seen ())
        (lines
           (open_list @ [ "list"; "A 160/840"; "wait 50"; "B 160/840" ] @ leave))
    );
    ( "a bonus item: one more A" >:: fun _ ->
      let steps, seen, _ = fake_game_steps [ None; Some P.Dialog ] in
      assert_that (P.run steps (order [ buy 2 "poke-ball" 10 200 ])) is_ok;
      assert_that (seen ())
        (lines
           (open_list @ [ "list" ] @ times 2 "Down 160/840"
          @ [ "A 160/840"; "wait 50" ] @ times 9 "Up 160/80"
           @ [ "A 160/1000"; "A 160/1840"; "A 160/840"; "wait 50" ]
           @ [ "A 160/840"; "list" ] @ leave)) );
    ( "the overworld after a row's A fails, without the B's" >:: fun _ ->
      let steps, seen, _ = fake_game_steps [ Some P.Overworld ] in
      assert_that
        (Result.map_error
           (fun (c : Engine_run.Failure.cause) -> c.code)
           (P.run steps (order [ buy 0 "potion" 1 200 ])))
        (is_error_and_holds (equal_to ~printer:Fun.id "mart_in_overworld"));
      assert_that (seen ())
        (lines (open_list @ [ "list"; "A 160/840"; "wait 50" ])) );
    ( "the bell's Yes/No, no clerk's menu: fails before any press" >:: fun _ ->
      let steps, seen, logged =
        fake_game_steps ~clerk:false [ Some P.Dialog ]
      in
      assert_that (failure_code steps) (code "mart_not_at_clerk");
      assert_that (seen ()) (lines []);
      assert_that (logged ()) no_purchase_logged );
    ( "the bell's Yes/No read as the clerk's: no list after its A fails"
    >:: fun _ ->
      let steps, seen, logged =
        fake_game_steps ~list:(fun _ -> None) [ None; Some P.Dialog ]
      in
      assert_that (failure_code steps) (code "mart_no_list");
      assert_that (seen ()) (lines open_list);
      assert_that (logged ()) no_purchase_logged );
    ( "no list after paying: not bought" >:: fun _ ->
      let steps, _, logged =
        fake_game_steps ~list:(fun n -> if n <= 2 then Some 0 else None) []
      in
      assert_that (failure_code steps) (code "mart_not_bought");
      assert_that (logged ()) no_purchase_logged );
    ( "a dialog with no list before the row: no full bag, a failure" >:: fun _ ->
      let steps, _, logged =
        fake_game_steps
          ~list:(fun n -> if n = 1 then Some 0 else None)
          [ Some P.Dialog ]
      in
      assert_that (failure_code steps) (code "mart_no_list");
      assert_that (logged ()) no_purchase_logged );
  ]

let () = run_test_tt_main ("sv mart purchase" >::: tests)
