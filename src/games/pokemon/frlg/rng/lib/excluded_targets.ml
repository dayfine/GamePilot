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

module J = Json_field

let target_of_json ~ctx j =
  let* fields = J.as_object ctx j in
  let where = ctx ^ "." in
  let* seed = J.int ~where "seed" fields in
  let* advance = J.int ~where "advance" fields in
  let* recorded_at_s = J.number ~where "recorded_at_s" fields in
  Ok { seed; advance; recorded_at_s }

let of_json ~ctx = function
  | `List items -> J.map_list (target_of_json ~ctx) items
  | _ -> J.error "%s must be a JSON list" ctx
