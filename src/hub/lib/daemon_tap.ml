type tap = { hold_ms : int; cooldown_ms : int }
type side = Left | Right

let default_tap = { hold_ms = 100; cooldown_ms = 50 }
let client = "gamepilot-hub/0.1"

let side_of_string = function
  | "left" -> Some Left
  | "right" -> Some Right
  | _ -> None

let string_of_side = function Left -> "left" | Right -> "right"

(* One batch on its own connection under the lease, until its batch_done. *)
let submit ~port ~owner commands =
  match
    Live.run ~port ~client ~lease:(owner, None) (fun () ->
        Effects.submit commands)
  with
  | batch_done -> Ok batch_done
  | exception Effects.Rpc_error e -> Error (Wire.Lease.describe_error e)
  | exception Effects.Disconnected why -> Error ("disconnected: " ^ why)
  | exception Unix.Unix_error (e, _, _) ->
      Error ("no daemon: " ^ Unix.error_message e)

let tap ~port ~owner t button =
  submit ~port ~owner
    [ Wire.press ~hold_ms:t.hold_ms ~cooldown_ms:t.cooldown_ms [ button ] ]

let tilt ~port ~owner side stick ~hold_ms =
  let press =
    match side with
    | Left -> Wire.press ~left_stick:stick ~hold_ms ~cooldown_ms:0 []
    | Right -> Wire.press ~right_stick:stick ~hold_ms ~cooldown_ms:0 []
  in
  submit ~port ~owner [ press ]
