module A = Safari_actions
module Cursor = Frlg_battle.Battle_cursor

type t = { actions : A.action list; mutable turn : int; mutable balls : int }

let start ~actions ~balls_left = { actions; turn = 0; balls = balls_left }

let next t =
  let action = A.turn t.actions t.turn in
  t.turn <- t.turn + 1;
  if action = A.Ball then t.balls <- t.balls - 1;
  action

let balls_left t = t.balls

(* The battle menu's corners: BALL top left, BAIT top right, ROCK bottom
   left, RUN bottom right (BattleSelectionArrowDetector's Safari boxes). *)
let presses = function
  | A.Ball -> Cursor.fight
  | A.Bait -> Cursor.bag
  | A.Rock -> Cursor.pokemon
  | A.Run -> Cursor.run_away

(* The battle steps' tap, 140 ms held and 260 ms apart. *)
type tap = { hold_ms : int; gap_ms : int }

let tap = { hold_ms = 140; gap_ms = 260 }

let choose ~log t _item =
  let action = next t in
  log
    (Printf.sprintf "FRLG Safari: %s (turn %d, %d balls left)" (A.name action)
       t.turn t.balls);
  let press b = Wire.press ~hold_ms:tap.hold_ms ~cooldown_ms:tap.gap_ms [ b ] in
  ignore (Effects.submit (List.map press (presses action)) : Wire.batch_done);
  true

let table_actions ~log ~species =
  match A.load () with
  | Ok table -> A.actions table ~species ~balls_left:A.max_balls
  | Error e ->
      log ("FRLG Safari: no turn table (" ^ e ^ "): BALL each turn");
      []

let battle_steps ~log ~species ?on_frame () =
  let actions = table_actions ~log ~species in
  log
    (Printf.sprintf "FRLG Safari: %s's table, %d turns before BALL only" species
       (List.length actions));
  let t = start ~actions ~balls_left:A.max_balls in
  Frlg_battle.Battle_steps.make ~use_item:(choose ~log t) ?on_frame ~log ()

(* No bag in the Safari Zone: [use_item] is the turn. *)
let throw
    (battle :
      Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps) _choice
    ball =
  let item : Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.item =
    { pocket = Poke_balls; row = 0; on_slot = None }
  in
  Ok
    (if battle.use_item item then Battle_ball.Thrown ball
     else Battle_ball.Not_thrown "the Safari turn was not taken")
