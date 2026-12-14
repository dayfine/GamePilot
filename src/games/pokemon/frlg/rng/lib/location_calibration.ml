(* GamePilot's own: one press sequence's calibration at one location. *)

type t = {
  ingame_offset : int option;
  csf_offset : float option;
  miss_history : Rng_miss_history.t;
  landing_parity : Landing_parity.t option;
  excluded_targets : Excluded_targets.t;
}

let ( let* ) = Result.bind

let empty =
  {
    ingame_offset = None;
    csf_offset = None;
    miss_history = [];
    landing_parity = None;
    excluded_targets = [];
  }

let is_empty t = t = empty
let opt name f = Option.fold ~none:[] ~some:(fun v -> [ (name, f v) ])

let to_json t =
  `Assoc
    (opt "ingame_offset" (fun n -> `Int n) t.ingame_offset
    @ opt "csf_offset" (fun c -> `Float c) t.csf_offset
    @ (if t.miss_history = [] then []
       else [ ("miss_history", Rng_miss_history.to_json t.miss_history) ])
    @ opt "landing_parity" Landing_parity.to_json t.landing_parity
    @
    if t.excluded_targets = [] then []
    else [ ("excluded_targets", Excluded_targets.to_json t.excluded_targets) ])

let ingame ~ctx = function
  | None -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> Error (ctx ^ ".ingame_offset must be an integer")

let csf ~ctx = function
  | None -> Ok None
  | Some (`Float c) -> Ok (Some c)
  | Some (`Int n) -> Ok (Some (float_of_int n))
  | Some _ -> Error (ctx ^ ".csf_offset must be a number")

let history ~ctx = function
  | None -> Ok []
  | Some j -> Rng_miss_history.of_json ~ctx:(ctx ^ ".miss_history") j

let parity ~ctx = function
  | None -> Ok None
  | Some j ->
      Landing_parity.of_json ~ctx:(ctx ^ ".landing_parity") j
      |> Result.map Option.some

let excluded ~ctx = function
  | None -> Ok []
  | Some j -> Excluded_targets.of_json ~ctx:(ctx ^ ".excluded_targets") j

let of_fields ~ctx fields =
  let field name = List.assoc_opt name fields in
  let* ingame_offset = ingame ~ctx (field "ingame_offset") in
  let* csf_offset = csf ~ctx (field "csf_offset") in
  let* miss_history = history ~ctx (field "miss_history") in
  let* landing_parity = parity ~ctx (field "landing_parity") in
  let* excluded_targets = excluded ~ctx (field "excluded_targets") in
  Ok
    {
      ingame_offset;
      csf_offset;
      miss_history;
      landing_parity;
      excluded_targets;
    }

let of_json ~ctx = function
  | `Assoc fields -> of_fields ~ctx fields
  | _ -> Error (ctx ^ ": expected a JSON object")

type map = ((Press_sequence.t * string) * t) list

let map_to_json (m : map) =
  let of_sequence s =
    List.filter_map
      (fun ((s', l), c) -> if s' = s then Some (l, to_json c) else None)
      m
  in
  `Assoc
    (List.filter_map
       (fun s ->
         match of_sequence s with
         | [] -> None
         | ls -> Some (Press_sequence.name s, `Assoc ls))
       Press_sequence.all)

let parse_location ~ctx sequence acc (location, value) =
  let* m = acc in
  let* c = of_json ~ctx:(ctx ^ "." ^ location) value in
  Ok (if is_empty c then m else m @ [ ((sequence, location), c) ])

let parse_sequence ~ctx acc (name, value) =
  let* m = acc in
  let ctx = ctx ^ "." ^ name in
  match (Press_sequence.of_name name, value) with
  | None, _ -> Error (ctx ^ ": unknown press sequence")
  | Some sequence, `Assoc ls ->
      List.fold_left (parse_location ~ctx sequence) (Ok m) ls
  | Some _, _ -> Error (ctx ^ " must be a JSON object")

let map_of_json ~ctx = function
  | `Assoc sequences -> List.fold_left (parse_sequence ~ctx) (Ok []) sequences
  | _ -> Error (ctx ^ " must be a JSON object")
