(* GamePilot's own: targets to avoid at one location, aged like misses. *)

type target = { seed : int; advance : int; recorded_at_s : float }
type t = target list

let ( let* ) = Result.bind
let max_targets = Rng_miss_history.max_samples

let fresh ~now_s t =
  List.filter
    (fun x -> now_s -. x.recorded_at_s <= Rng_miss_history.max_age_s)
    t
  |> List.filteri (fun i _ -> i < max_targets)

let pairs t = List.map (fun x -> (x.seed, x.advance)) t

let add ~now_s (seed, advance) t =
  let others =
    List.filter (fun x -> (x.seed, x.advance) <> (seed, advance)) t
  in
  fresh ~now_s ({ seed; advance; recorded_at_s = now_s } :: others)

let target_to_json x =
  `Assoc
    [
      ("seed", `Int x.seed);
      ("advance", `Int x.advance);
      ("recorded_at_s", `Float x.recorded_at_s);
    ]

let to_json t = `List (List.map target_to_json t)

let number = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let target_of_fields ~ctx fields =
  let field name = List.assoc_opt name fields in
  match
    (field "seed", field "advance", Option.bind (field "recorded_at_s") number)
  with
  | Some (`Int seed), Some (`Int advance), Some recorded_at_s ->
      Ok { seed; advance; recorded_at_s }
  | _ -> Error (ctx ^ ": needs integer seed and advance, and recorded_at_s")

let target_of_json ~ctx = function
  | `Assoc fields -> target_of_fields ~ctx fields
  | _ -> Error (ctx ^ ": expected a JSON object")

let cons_target ~ctx j acc =
  let* rest = acc in
  let* x = target_of_json ~ctx j in
  Ok (x :: rest)

let of_json ~ctx = function
  | `List items -> List.fold_right (cons_target ~ctx) items (Ok [])
  | _ -> Error (ctx ^ " must be a JSON list")
