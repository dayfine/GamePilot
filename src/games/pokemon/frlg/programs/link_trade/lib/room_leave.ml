module TC = Frlg_readers.Trade_center
open Link_input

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

let leave c ~role () =
  List.iter (walk c) (door_taps role);
  poll c ~timeout_ms:c.leave_timeout_ms ~label:"leave_trade_center"
    (leave_step c)
