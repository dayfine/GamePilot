type role = Host | Joiner

type t = {
  rounds : int;
  host_resets : bool;
  catch : bool option;
  ball : string;
  move_slot : int;
  cheer_turn : int option;
}

let ( let* ) = Result.bind

type bounds = {
  min_rounds : int;
  min_move_slot : int;
  max_move_slot : int;
  min_cheer_turn : int;
}

let bounds =
  { min_rounds = 0; min_move_slot = 1; max_move_slot = 4; min_cheer_turn = 1 }

let default =
  {
    rounds = bounds.min_rounds;
    host_resets = true;
    catch = None;
    ball = "poke";
    move_slot = bounds.min_move_slot;
    cheer_turn = None;
  }

let validate_cheer_turn = function
  | None -> Ok None
  | Some n when n >= bounds.min_cheer_turn -> Ok (Some n)
  | Some n -> Error (Printf.sprintf "cheer_turn must be >= 1 (got %d)" n)

let make ?(rounds = default.rounds) ?(host_resets = default.host_resets) ?catch
    ?(ball = default.ball) ?(move_slot = default.move_slot) ?cheer_turn () =
  let ball = String.trim ball in
  if rounds < bounds.min_rounds then
    Error (Printf.sprintf "rounds must be >= 0 (got %d)" rounds)
  else if ball = "" then Error "ball must not be empty"
  else if move_slot < bounds.min_move_slot || move_slot > bounds.max_move_slot
  then
    Error
      (Printf.sprintf "move_slot must be between %d and %d (got %d)"
         bounds.min_move_slot bounds.max_move_slot move_slot)
  else
    let* cheer_turn = validate_cheer_turn cheer_turn in
    Ok { rounds; host_resets; catch; ball; move_slot; cheer_turn }

let catch_for_role config = function
  | Joiner -> Option.value config.catch ~default:true
  | Host -> Option.value config.catch ~default:(not config.host_resets)

let parse_bool ~key raw =
  match String.lowercase_ascii (String.trim raw) with
  | "true" -> Ok true
  | "false" -> Ok false
  | _ -> Error (Printf.sprintf "%s must be true or false (got %S)" key raw)

let parse_int ~key raw =
  match int_of_string_opt (String.trim raw) with
  | Some n -> Ok n
  | None -> Error (Printf.sprintf "%s must be an integer (got %S)" key raw)

let parse_opt_int ~key = function
  | None -> Ok None
  | Some raw ->
      let* n = parse_int ~key raw in
      Ok (Some n)

let parse_opt_bool ~key = function
  | None -> Ok None
  | Some raw ->
      let* b = parse_bool ~key raw in
      Ok (Some b)

let from_lookup find =
  let* rounds =
    match find "rounds" with
    | None -> Ok default.rounds
    | Some raw -> parse_int ~key:"rounds" raw
  in
  let* host_resets =
    match find "host_resets" with
    | None -> Ok default.host_resets
    | Some raw -> parse_bool ~key:"host_resets" raw
  in
  let* catch = parse_opt_bool ~key:"catch" (find "catch") in
  let ball = Option.value (find "ball") ~default:default.ball in
  let* move_slot =
    match find "move_slot" with
    | None -> Ok default.move_slot
    | Some raw -> parse_int ~key:"move_slot" raw
  in
  let* cheer_turn = parse_opt_int ~key:"cheer_turn" (find "cheer_turn") in
  make ~rounds ~host_resets ?catch ~ball ~move_slot ?cheer_turn ()

let of_options opts = from_lookup (Run_options.find opts)

let known_keys =
  [ "rounds"; "host_resets"; "catch"; "ball"; "move_slot"; "cheer_turn" ]

let check_pairs pairs =
  let rec loop seen = function
    | [] -> Ok ()
    | (k, _) :: rest ->
        if not (List.mem k known_keys) then
          Error (Printf.sprintf "unknown option %S" k)
        else if List.mem k seen then
          Error (Printf.sprintf "duplicate option %S" k)
        else loop (k :: seen) rest
  in
  loop [] pairs

let of_pairs pairs =
  let* () = check_pairs pairs in
  from_lookup (fun k -> List.assoc_opt k pairs)
