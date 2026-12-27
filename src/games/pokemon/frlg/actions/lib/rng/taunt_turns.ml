module CS = Pokemon_catch.Catch_state

type t = {
  saved_sleep : int;
  mutable asleep_turns : int;
  mutable last_turn : int;
}

(* A new sleep lasts 2 to 5 of the roamer's turns (pokefirered's
   battle_script_commands.c, SetMoveEffect), and Taunt lasts the turn it lands
   and the next (battle_util.c, tauntTimer): from the third turn it covers the
   likeliest wakes. *)
let risky_sleep_turn = 3
let start ~saved_sleep = { saved_sleep; asleep_turns = 0; last_turn = -1 }

(* A menu asked again (a move refused) is the same turn. *)
let count_turn t (s : CS.t) =
  if s.turn <> t.last_turn then (
    t.last_turn <- s.turn;
    match s.foe_status with
    | Some CS.Asleep -> t.asleep_turns <- t.asleep_turns + 1
    | Some _ -> t.asleep_turns <- 0
    | None -> ())

let due t (s : CS.t) =
  count_turn t s;
  s.foe_status = Some CS.Asleep
  &&
  if s.turn <= t.saved_sleep then t.saved_sleep > 0 && s.turn = t.saved_sleep
  else t.asleep_turns = risky_sleep_turn
