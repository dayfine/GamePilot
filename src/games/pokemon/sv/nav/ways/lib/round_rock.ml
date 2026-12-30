module Ways = Sv_ground_shape.Ways_ahead

type round = { heading : float; until_ms : float }

type t = {
  read_ms : float;  (** the last ground read *)
  in_a_row : int;  (** so many grounds with rock close ahead *)
  round : round option;
}

let start = { read_ms = Float.neg_infinity; in_a_row = 0; round = None }

(* In seconds of running. *)
let close = 2.

(* A side is open where the ground goes on for this much longer. *)
let further = 1.

(* The five ways a player running straight on would meet. *)
let ahead_deg = 10.
let least_blocked = 3

(* Grass on a crest reads as rock, by how it moves. *)
let most_grass = 0.4
let least_in_a_row = 2
let nearest_side_deg = 15.
let furthest_side_deg = 45.
let least_open = 3

(* Ways next to each other are 5 degrees apart. *)
let together_deg = 10.
let ms_per_s = 1000.

let blocked_ahead (near : Way_shown.near) =
  List.filter
    (fun (w : Ways.way) ->
      Float.abs w.turn <= ahead_deg && w.found = Blocked && w.at < close)
    near.ways

let open_turns (near : Way_shown.near) =
  let is_open (w : Ways.way) =
    let aside = Float.abs w.turn in
    aside >= nearest_side_deg && aside <= furthest_side_deg && w.found <> Unseen
    && w.at >= close +. further
  in
  let turns =
    List.filter is_open near.ways |> List.map (fun (w : Ways.way) -> w.turn)
  in
  let beside turn =
    List.filter (fun o -> Float.abs (o -. turn) <= together_deg) turns
  in
  List.filter (fun turn -> List.length (beside turn) >= least_open) turns

(* The open way that takes the player least off where the leg leads, a little
   into the opening. *)
let into (near : Way_shown.near) ~wanted turns =
  let off turn =
    Float.abs (Sv_rules.Goal_route.wrap (near.camera +. turn -. wanted))
  in
  let least best turn = if off turn < off best then turn else best in
  match turns with
  | [] -> None
  | first :: rest ->
      let turn = List.fold_left least first rest in
      let inward = Float.copy_sign (together_deg /. 2.) turn in
      Some (Sv_rules.Goal_route.wrap (near.camera +. turn +. inward))

(* Where to run instead, and until the rock is passed. *)
let round_it (near : Way_shown.near) ~wanted =
  let blocked = blocked_ahead near in
  if List.length blocked < least_blocked || near.grass >= most_grass then None
  else
    let far =
      List.fold_left (fun far (w : Ways.way) -> Float.max far w.at) 0. blocked
    in
    into near ~wanted (open_turns near)
    |> Option.map (fun heading ->
           { heading; until_ms = near.at_ms +. (far *. ms_per_s) })

let look t (near : Way_shown.near) ~wanted =
  if near.at_ms <= t.read_ms then t
  else
    match round_it near ~wanted with
    | None -> { t with read_ms = near.at_ms; in_a_row = 0 }
    | Some round ->
        let in_a_row = t.in_a_row + 1 in
        let round =
          if in_a_row >= least_in_a_row then Some round else t.round
        in
        { read_ms = near.at_ms; in_a_row; round }

let heading t ~at_ms =
  match t.round with
  | Some { heading; until_ms } when at_ms < until_ms -> Some heading
  | Some _ | None -> None
