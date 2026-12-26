module TC = Frlg_readers.Trade_center
open Link_input

let ( let* ) = Result.bind

(* From the west chair to the Trade Center's door. *)
let door_taps : Link_trade.role -> Wire.button list = function
  | Left -> [ Down; Down; Right; Down; Down ]
  | Right -> []

let on_upstairs m = Option.is_some (Frlg_readers.Upstairs_column.player_x m)

let leave_step c m =
  if on_upstairs m then Done ()
  else
    match TC.classify m with
    | TC.Dialog_prompt { yes_no = Some false; _ } ->
        menu c Wire.Up;
        Continue
    | TC.Dialog_prompt { yes_no = Some true; _ }
    | TC.Dialog_prompt { advance_arrow = true; _ } ->
        text c Wire.A;
        Continue
    | _ -> Continue

(* On the door's step the room's plain view goes: the leave question, then the
   goodbye. *)
let question_shows c =
  Result.is_ok
    (poll c ~timeout_ms:c.door_timeout_ms ~label:"door" (fun m ->
         if TC.classify m <> TC.Other || on_upstairs m then Done ()
         else Continue))

(* Still in the room, a tap was dropped. DOWN alone reaches the door when a DOWN
   was lost; left of the door it stops at the wall, where RIGHT is still to
   do. *)
let door_again c =
  walk c Wire.Down;
  question_shows c
  ||
  (List.iter (walk c) [ Wire.Right; Wire.Down ];
   question_shows c)

let rec to_door c ~tries =
  if question_shows c then Ok ()
  else if tries = 0 then Error "leave_trade_center: not at the door"
  else if door_again c then Ok ()
  else to_door c ~tries:(tries - 1)

let walk_out c = function
  | Link_trade.Right -> Ok ()
  | Left ->
      List.iter (walk c) (door_taps Left);
      to_door c ~tries:c.door_tries

let leave c ~role () =
  let* () = walk_out c role in
  poll c ~timeout_ms:c.leave_timeout_ms ~label:"leave_trade_center"
    (leave_step c)
