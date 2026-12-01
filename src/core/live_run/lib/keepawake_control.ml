module Toggle = Console_claim.Keepawake_toggle
module Claim = Console_claim.Claim

let ( let* ) = Result.bind

type told = Told of Wire.Keepawake.setting | No_daemon | Not_told of string

let wire_setting (s : Toggle.setting) : Wire.Keepawake.setting =
  { seconds = (if s.on then s.seconds else 0); key = s.key }

let check_key key =
  if key = Toggle.default_key || Option.is_some (Wire.button_of_string key) then
    Ok ()
  else Error ("not a keep-awake key: " ^ key ^ " (a button, or RStickNudge)")

let tell port setting =
  match Daemon_keepawake.set ~port (wire_setting setting) with
  | Ok in_force -> Told in_force
  | Error e -> Not_told e

(* The daemon the console's holder runs now, if any. *)
let daemon_port ~root key =
  match Claim.read ~root key with
  | Held { holder = { daemon = Some d; _ }; _ } -> Some d.port
  | Held _ | Free | Held_unread _ -> None

let toggle ~root key ~owner ~on ?seconds ?key:press_key () =
  let* () = Option.fold ~none:(Ok ()) ~some:check_key press_key in
  let* last = Toggle.read ~root key in
  let setting = Toggle.turned ~on ?seconds ?key:press_key last in
  let* () = Toggle.set ~root key ~owner setting in
  let told =
    match daemon_port ~root key with
    | Some port -> tell port setting
    | None -> No_daemon
  in
  Ok (setting, told)

let tell_new_daemon held ~port =
  match Toggle.read ~root:(Claim.held_root held) (Claim.held_key held) with
  | Ok (Some t) -> tell port t.setting
  | Ok None -> No_daemon
  | Error e -> Not_told e

let describe_told = function
  | Told s when s.seconds = 0 -> "the console's daemon has it off now"
  | Told s ->
      Printf.sprintf "the console's daemon presses %s after %d s idle now" s.key
        s.seconds
  | No_daemon -> "no daemon runs on it now; the next one takes it"
  | Not_told e -> "the console's daemon was not told (" ^ e ^ "); saved"
