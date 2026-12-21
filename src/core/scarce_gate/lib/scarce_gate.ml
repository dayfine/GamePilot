(* Whether a run asks the scarce-run gate, and for which console
   (Scarce_gate.mli). The flags are read as dev/scarce/console_run.sh reads
   them; each rule below is one of its cases or one of the hook's patterns in
   dev/scarce-run.conf: --console ID that is not the emulator, --consoles,
   --serial, --capture, or --backend switch without --replay. One more is a run
   the hook cannot see: no backend flag where consoles.json lists one console,
   a Switch (Console_config.expand_console_flag gives the run that console). An
   agent's run whose console cannot be told is refused, as console_run.sh does. *)

type decision = Not_a_console_run | Human | Ask of string

type context = {
  consoles : Console_config.t;
  stdin_is_terminal : bool;
  getenv : string -> string option;
}

let human_env = "SCARCE_RUN_HUMAN"

(* [key value] or [key=value]. *)
let value_of key = function
  | k :: v :: rest when k = key -> Some (v, rest)
  | a :: rest when String.starts_with ~prefix:(key ^ "=") a ->
      let start = String.length key + 1 in
      Some (String.sub a start (String.length a - start), rest)
  | _ -> None

(* The value after the last [key]: a flag given twice keeps its last value, as
   gamepilot reads it. *)
let last_value key flags =
  let rec go found = function
    | [] -> found
    | _ :: rest as args -> (
        match value_of key args with
        | Some (v, after) -> go (Some v) after
        | None -> go found rest)
  in
  go None flags

let has key flags =
  List.exists
    (fun a -> a = key || String.starts_with ~prefix:(key ^ "=") a)
    flags

let is_switch (c : Console_config.console) =
  match c.backend with Switch _ -> true | Mgba _ -> false

(* A name consoles.json does not list, as console_run.sh spells it: lower case,
   blanks as dashes, console- in front. [None]: the emulator. *)
let spelled name =
  let id =
    String.map (function ' ' -> '-' | c -> Char.lowercase_ascii c) name
  in
  if String.starts_with ~prefix:"mgba" id then None
  else if String.starts_with ~prefix:"console-" id then Some id
  else Some ("console-" ^ id)

(* The Switch console a name picks (Console_name's forms); [None] for the
   emulator. *)
let named consoles name =
  match Console_config.lookup consoles name with
  | Ok c -> if is_switch c then Some c.id else None
  | Error _ -> spelled name

let fix = "Fix: name the console in the run with --console ID"

(* --console ID that is not the emulator. *)
let by_console ctx flags =
  Option.map Result.ok
    (Option.bind (last_value "--console" flags) (named ctx.consoles))

(* --consoles A,B: a program on several consoles. *)
let by_consoles ctx flags =
  let several ids =
    Printf.sprintf
      "this run is on several consoles (%s), and a gate launch is on one. %s"
      (String.concat ", " ids) fix
  in
  Option.bind (last_value "--consoles" flags) (fun names ->
      match
        List.filter_map (named ctx.consoles) (String.split_on_char ',' names)
      with
      | [] -> None
      | [ id ] -> Some (Ok id)
      | ids -> Some (Error (several ids)))

let has_devices ~serial ~capture (c : Console_config.console) =
  match c.backend with
  | Switch s -> s.capture = capture && s.serial = Some serial
  | Mgba _ -> false

(* The Switch consoles the devices may be, and why none or several are: those
   with --serial and --capture; with not both, every Switch console listed. *)
let device_matches consoles flags =
  let switches = List.filter is_switch consoles in
  match (last_value "--serial" flags, last_value "--capture" flags) with
  | Some serial, Some capture ->
      ( List.filter (has_devices ~serial ~capture) switches,
        "no console in consoles.json has this --serial and --capture" )
  | _ ->
      ( switches,
        "--backend switch names no console, and consoles.json does not list \
         exactly one Switch console" )

let unknown_console why =
  Printf.sprintf
    "%s, so the gate cannot tell which console this run is on. %s (in place of \
     --backend, --serial and --capture)"
    why fix

let devices_console consoles flags =
  match device_matches consoles flags with
  | [ c ], _ -> Ok c.Console_config.id
  | _, why -> Error (unknown_console why)

(* --serial, --capture, or --backend switch without --replay (the dry run on
   the fake board). *)
let by_devices ctx flags =
  let switch_backend =
    last_value "--backend" flags = Some "switch" && not (has "--replay" flags)
  in
  if has "--serial" flags || has "--capture" flags || switch_backend then
    Some (devices_console ctx.consoles flags)
  else None

(* No console named and no backend flag (Console_config.only_console): the
   only configured console, when it is a Switch. *)
let by_only_console ~implicit_console ctx flags =
  let names_backend =
    List.exists
      (fun key -> has key flags)
      [ "--console"; "--backend"; "--capture"; "--mgba-port"; "--replay" ]
  in
  let env_console =
    match ctx.getenv Console_config.console_id_env with
    | Some id -> String.trim id <> ""
    | None -> false
  in
  match ctx.consoles with
  | [ c ] when implicit_console && is_switch c ->
      if names_backend || env_console then None else Some (Ok c.id)
  | _ -> None

let console_run ~implicit_console ctx flags =
  List.find_map
    (fun rule -> rule ctx flags)
    [ by_console; by_consoles; by_devices; by_only_console ~implicit_console ]

let is_human ctx = ctx.stdin_is_terminal || ctx.getenv human_env = Some "1"

let decide ?(implicit_console = true) ctx flags =
  match console_run ~implicit_console ctx flags with
  | None -> Ok Not_a_console_run
  | Some _ when is_human ctx -> Ok Human
  | Some (Ok resource) -> Ok (Ask resource)
  | Some (Error e) -> Error e
