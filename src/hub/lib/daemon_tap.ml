type tap = { hold_ms : int; cooldown_ms : int }

let default_tap = { hold_ms = 100; cooldown_ms = 50 }
let client = "gamepilot-hub/0.1"

let describe_rpc (e : Wire.error) =
  match Wire.Lease.refusal e with
  | Some holder -> "refused: input lease held by " ^ Wire.Lease.describe holder
  | None -> Printf.sprintf "daemon error %d: %s" e.code e.message

let tap ~port ~owner t button =
  let commands =
    [ Wire.press ~hold_ms:t.hold_ms ~cooldown_ms:t.cooldown_ms [ button ] ]
  in
  match
    Live.run ~port ~client ~lease:(owner, None) (fun () ->
        Effects.submit commands)
  with
  | batch_done -> Ok batch_done
  | exception Effects.Rpc_error e -> Error (describe_rpc e)
  | exception Effects.Disconnected why -> Error ("disconnected: " ^ why)
  | exception Unix.Unix_error (e, _, _) ->
      Error ("no daemon: " ^ Unix.error_message e)
