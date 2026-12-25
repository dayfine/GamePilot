(* Battle_ball's choice of the ball to throw, on a pocket in a list
   (Fake_ball_pocket): the ball the plan names wherever its row is, no other in
   its place, and a Master Ball only when the plan names it. *)

open Frlg_actions
module Pocket = Fake_ball_pocket

let case name input expectation = { Table_test.name; input; expectation }

(* Each throw's outcome, then what left the pocket and whether the bag closed. *)
let throws ?unread_finds ?(times = 1) rows choice ball () =
  let pocket = Pocket.make ?unread_finds rows in
  let throw _ =
    match
      Battle_ball.throw_with (Pocket.game_steps pocket) ~log:ignore choice ball
    with
    | Thrown shown -> "threw " ^ shown
    | Not_thrown why -> why
  in
  Printf.sprintf "%s; %d thrown, bag %s"
    (String.concat ", " (List.init times throw))
    (List.length (Pocket.thrown pocket))
    (if pocket.is_open then "open" else "closed")

let logged () =
  let lines = ref [] in
  let pocket = Pocket.make [ "GREAT BALL"; "LUXURY BALL" ] in
  let log line = lines := line :: !lines in
  ignore
    (Battle_ball.throw_with (Pocket.game_steps pocket) ~log
       (On_row { row = 0; master_ok = false })
       "row 0's ball"
      : Battle_ball.outcome);
  String.concat "; " (List.rev !lines)

let balls = [ "GREAT BALL"; "LUXURY BALL"; "MASTER BALL" ]
let row ?(master_ok = false) row = Battle_ball.On_row { row; master_ok }

let cases =
  [
    case "named: found below another ball"
      (throws balls Named "luxury-ball")
      "threw LUXURY BALL; 1 thrown, bag closed";
    case "named: the last one gone, no other ball in its place"
      (throws ~times:2 balls Named "luxury-ball")
      "threw LUXURY BALL, no luxury-ball found in the Poké Balls pocket; 1 \
       thrown, bag closed";
    case "named: not in the pocket"
      (throws [ "MASTER BALL" ] Named "luxury-ball")
      "no luxury-ball found in the Poké Balls pocket; 0 thrown, bag closed";
    case "named: a list that did not read is read once more"
      (throws ~unread_finds:1 balls Named "luxury-ball")
      "threw LUXURY BALL; 1 thrown, bag closed";
    case "named: the Master Ball the plan names"
      (throws balls Named "master-ball")
      "threw MASTER BALL; 1 thrown, bag closed";
    case "a row: the ball on it"
      (throws balls (row 1) "row 1's ball")
      "threw LUXURY BALL; 1 thrown, bag closed";
    case "a row: its Master Ball is not thrown"
      (throws balls (row 2) "row 2's ball")
      "the row holds a Master Ball, which the plan does not name; 0 thrown, \
       bag closed";
    case "a row: its Master Ball, allowed"
      (throws balls (row ~master_ok:true 2) "row 2's ball")
      "threw MASTER BALL; 1 thrown, bag closed";
    case "a row past the list"
      (throws balls (row 3) "row 3's ball")
      "no ball on that row; 0 thrown, bag closed";
    case "the log names the ball the row shows" logged
      "Bag: throwing the GREAT BALL (asked for row 0's ball).";
  ]

let () = Table_test.run "battle_ball" cases
