(* Multi-console CLI flags for gamepilot run (Multi_console_flags.mli). *)

let ( let* ) = Result.bind

type selection = None_given | Consoles of string list | Mgba_ports of int list

type t = {
  selection : selection;
  slot_options : (string * (string * string) list) list;
}

let empty = { selection = None_given; slot_options = [] }
let min_port = 1
let max_port = 65535

let check_unique ~what items =
  let rec go seen = function
    | [] -> Ok ()
    | x :: _ when List.mem x seen ->
        Error (Printf.sprintf "duplicate %s %s" what x)
    | x :: rest -> go (x :: seen) rest
  in
  go [] items

let parse_consoles text =
  let raw = String.split_on_char ',' text |> List.map String.trim in
  if text = "" || List.exists (fun s -> s = "") raw then
    Error (Printf.sprintf "bad --consoles %s: empty console id" text)
  else
    let* () =
      Result.map_error
        (fun e -> Printf.sprintf "bad --consoles %s: %s" text e)
        (check_unique ~what:"console" raw)
    in
    Ok raw

let parse_port text s =
  match int_of_string_opt s with
  | Some p when p >= min_port && p <= max_port -> Ok p
  | _ ->
      Error
        (Printf.sprintf "bad --mgba-ports %s: invalid port %s" text
           (if s = "" then "<empty>" else s))

let parse_mgba_ports text =
  if text = "" then Error "bad --mgba-ports: empty port list"
  else
    let raw = String.split_on_char ',' text |> List.map String.trim in
    let rec go acc = function
      | [] -> Ok (List.rev acc)
      | s :: rest ->
          let* p = parse_port text s in
          go (p :: acc) rest
    in
    let* ports = go [] raw in
    let* () =
      Result.map_error
        (fun e -> Printf.sprintf "bad --mgba-ports %s: %s" text e)
        (check_unique ~what:"port" (List.map string_of_int ports))
    in
    Ok ports

let parse_one_pair text item =
  Result.map_error
    (fun e -> Printf.sprintf "bad --slot-options %s: %s" text e)
    (Run_options.pair item)

let rec parse_pair_list text acc = function
  | [] -> Ok (List.rev acc)
  | item :: rest ->
      let* pair = parse_one_pair text item in
      parse_pair_list text (pair :: acc) rest

let parse_option_pairs text pairs_text =
  if pairs_text = "" then
    Error (Printf.sprintf "bad --slot-options %s: missing key=value" text)
  else parse_pair_list text [] (String.split_on_char ',' pairs_text)

let parse_slot_options text =
  match String.index_opt text ':' with
  | None ->
      Error
        (Printf.sprintf "bad --slot-options %s: expected <slot>:<k=v,...>" text)
  | Some idx ->
      let slot = String.trim (String.sub text 0 idx) in
      let rest =
        String.sub text (idx + 1) (String.length text - idx - 1) |> String.trim
      in
      if slot = "" then
        Error (Printf.sprintf "bad --slot-options %s: empty slot name" text)
      else
        let* pairs = parse_option_pairs text rest in
        Ok (slot, pairs)

let merge_slot_options existing (slot, pairs) =
  let rec go acc found = function
    | [] ->
        let base = List.rev acc in
        if found then base else base @ [ (slot, pairs) ]
    | (s, ps) :: rest when s = slot -> go ((s, ps @ pairs) :: acc) true rest
    | item :: rest -> go (item :: acc) found rest
  in
  go [] false existing

let set_selection t sel =
  match (t.selection, sel) with
  | None_given, _ -> Ok { t with selection = sel }
  | Consoles _, Consoles _ -> Error "--consoles given more than once"
  | Mgba_ports _, Mgba_ports _ -> Error "--mgba-ports given more than once"
  | _ -> Error "--consoles and --mgba-ports cannot be combined"

let parse args =
  let rec go t kept = function
    | [] -> Ok (t, List.rev kept)
    | [ "--consoles" ] -> Error "--consoles needs a value"
    | "--consoles" :: v :: rest ->
        let* ids = parse_consoles v in
        let* t = set_selection t (Consoles ids) in
        go t kept rest
    | [ "--mgba-ports" ] -> Error "--mgba-ports needs a value"
    | "--mgba-ports" :: v :: rest ->
        let* ports = parse_mgba_ports v in
        let* t = set_selection t (Mgba_ports ports) in
        go t kept rest
    | [ "--slot-options" ] -> Error "--slot-options needs a value"
    | "--slot-options" :: v :: rest ->
        let* entry = parse_slot_options v in
        let slot_options = merge_slot_options t.slot_options entry in
        go { t with slot_options } kept rest
    | a :: rest -> go t (a :: kept) rest
  in
  go empty [] args

let valid_slot_key ~count ~roles slot =
  match int_of_string_opt slot with
  | Some idx when idx >= 0 && idx < count -> true
  | _ -> List.mem slot roles

let unknown_slot_error ~program ~count ~roles slot =
  let role_hint =
    if roles = [] then "" else " or " ^ String.concat ", " roles
  in
  Printf.sprintf "%s: unknown --slot-options slot %s (expected 0..%d%s)" program
    slot (count - 1) role_hint

let rec validate_slot_options ~program ~count ~roles = function
  | [] -> Ok ()
  | (slot, _) :: rest ->
      if valid_slot_key ~count ~roles slot then
        validate_slot_options ~program ~count ~roles rest
      else Error (unknown_slot_error ~program ~count ~roles slot)

let selection_count = function
  | None_given -> 0
  | Consoles ids -> List.length ids
  | Mgba_ports ports -> List.length ports

let validate_single ~program t =
  if t.selection = None_given && t.slot_options = [] then Ok ()
  else
    Error
      (Printf.sprintf
         "%s is a single-console program; --consoles, --mgba-ports and \
          --slot-options are not supported"
         program)

let validate_multi ~program ~min_consoles ~max_consoles ~roles t =
  let count = selection_count t.selection in
  if t.selection = None_given then
    Error
      (Printf.sprintf
         "%s requires %d..%d consoles (%s); pass --consoles or --mgba-ports"
         program min_consoles max_consoles (String.concat ", " roles))
  else if count < min_consoles || count > max_consoles then
    Error
      (Printf.sprintf "%s requires %d..%d consoles, got %d" program min_consoles
         max_consoles count)
  else validate_slot_options ~program ~count ~roles t.slot_options

let validate ~program (spec : Program_registry.console_spec) t =
  match spec with
  | Single -> validate_single ~program t
  | Multi { min_consoles; max_consoles; roles } ->
      validate_multi ~program ~min_consoles ~max_consoles ~roles t
