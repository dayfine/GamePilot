(* gamepilot console keepawake on|off --console ID [--seconds N] [--key KEY]
   [--owner NAME]: turns the console's keep-awake on or off now
   (docs/design/Console-Control.md, "Keep-awake"), as the hub's and the watch
   page's toggles do. The setting is saved in the console's console.json and
   told to the daemon its holder runs now; it holds until the next run starts,
   which applies its own default again. *)

let usage =
  "  gamepilot console keepawake on|off --console ID [--seconds N] [--key KEY] \
   [--owner NAME]\n\
  \  (KEY: a button, or RStickNudge; on with neither uses the last toggle's, \
   else RStickNudge after 180 s)\n"

type flags = {
  console : string option;
  seconds : int option;
  key : string option;
  owner : string option;
}

let rec parse f = function
  | [] -> Ok f
  | "--console" :: v :: rest -> parse { f with console = Some v } rest
  | "--seconds" :: v :: rest -> (
      match int_of_string_opt v with
      | Some s -> parse { f with seconds = Some s } rest
      | None -> Error ("keepawake: bad --seconds " ^ v))
  | "--key" :: v :: rest -> parse { f with key = Some v } rest
  | "--owner" :: v :: rest -> parse { f with owner = Some v } rest
  | a :: _ -> Error ("keepawake: unknown argument " ^ a)

let on_of_word = function
  | "on" -> Ok true
  | "off" -> Ok false
  | w -> Error ("keepawake: on or off, not " ^ w ^ "\n" ^ usage)

let toggle on f =
  let ( let* ) = Result.bind in
  let* id =
    Option.to_result ~none:"keepawake: --console ID is required" f.console
  in
  let* key = Console_claim.Claim.key_of_console id in
  let owner = Console_claim.Owner.current ?flag:f.owner () in
  let* setting, told =
    Live_run.Keepawake_control.toggle
      ~root:(Console_claim.Claim.default_root ())
      key ~owner ~on ?seconds:f.seconds ?key:f.key ()
  in
  Printf.printf "console %s keep-awake %s until the next run; %s\n" key
    (Console_claim.Keepawake_toggle.describe setting)
    (Live_run.Keepawake_control.describe_told told);
  Ok 0

let no_flags = { console = None; seconds = None; key = None; owner = None }

let main = function
  | [] -> Error ("keepawake: on or off\n" ^ usage)
  | word :: args ->
      Result.bind (on_of_word word) (fun on ->
          Result.bind (parse no_flags args) (toggle on))
