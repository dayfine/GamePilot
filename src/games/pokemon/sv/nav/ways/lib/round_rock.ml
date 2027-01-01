module Ways = Sv_ground_shape.Ways_ahead

type round = { heading : float; until_ms : float }

type t = {
  read_ms : float;  (** the last ground read *)
  in_a_row : int;  (** so many grounds that would set the player off *)
  round : round option;
}

let start = { read_ms = Float.neg_infinity; in_a_row = 0; round = None }

(* In seconds of running. *)
let close = 2.

(* A long gentle slope can read as a drop 2-3 s off; closer than this is a real
   cliff edge or drop ahead. *)
let drop_close = 1.6

(* A side is open where the ground goes on for this much longer. *)
let further = 1.

(* The five ways a player running straight on would meet. *)
let ahead_deg = 10.
let least_blocked = 3

(* Grass on a crest reads as rock, by how it moves. *)
let most_grass = 0.4
let least_in_a_row = 2
let longest_gap_ms = 1_000.
let nearest_side_deg = 15.
let furthest_side_deg = 45.
let least_open = 3

(* Ways next to each other are this far apart. *)
let apart_deg = 5.
let ms_per_s = 1000.

let blocked_ahead (near : Way_shown.near) =
  let is_rock (w : Ways.way) =
    near.grass < most_grass && w.found = Blocked && w.at < close
  in
  let is_edge (w : Ways.way) =
    (w.found = Drop || w.found = Edge) && w.at < drop_close
  in
  List.filter
    (fun (w : Ways.way) ->
      Float.abs w.turn <= ahead_deg && (is_rock w || is_edge w))
    near.ways

(* The openings, each as its first and last way. *)
let openings (near : Way_shown.near) =
  let is_open (w : Ways.way) =
    let aside = Float.abs w.turn in
    aside >= nearest_side_deg && aside <= furthest_side_deg && w.found = Clear
    && w.at >= close +. further
  in
  let widen openings turn =
    match openings with
    | (first, last) :: rest when turn -. last <= apart_deg ->
        (first, turn) :: rest
    | openings -> (turn, turn) :: openings
  in
  let width = float_of_int (least_open - 1) *. apart_deg in
  List.filter is_open near.ways
  |> List.map (fun (w : Ways.way) -> w.turn)
  |> List.sort Float.compare |> List.fold_left widen []
  |> List.filter (fun (first, last) -> last -. first >= width)

(* The way through an opening that takes the player least off where the leg
   leads, but one way in from its sides. *)
let into (near : Way_shown.near) ~wanted openings =
  let wrap = Sv_rules.Goal_route.wrap in
  let wanted = wrap (wanted -. near.camera) in
  let through (first, last) =
    Float.min (last -. apart_deg) (Float.max (first +. apart_deg) wanted)
  in
  let off turn = Float.abs (wrap (turn -. wanted)) in
  let nearest a b = Float.compare (off a) (off b) in
  match List.sort nearest (List.map through openings) with
  | [] -> None
  | turn :: _ -> Some (wrap (near.camera +. turn))

(* Where to run instead, and until the rock or edge is passed. *)
let round_it (near : Way_shown.near) ~wanted =
  let blocked = blocked_ahead near in
  if List.length blocked < least_blocked then None
  else
    let far =
      List.fold_left (fun far (w : Ways.way) -> Float.max far w.at) 0. blocked
    in
    into near ~wanted (openings near)
    |> Option.map (fun heading ->
           { heading; until_ms = near.at_ms +. (far *. ms_per_s) })

let look t (near : Way_shown.near) ~wanted =
  if near.at_ms <= t.read_ms then t
  else
    match round_it near ~wanted with
    | None -> { t with read_ms = near.at_ms; in_a_row = 0 }
    | Some round ->
        let goes_on = near.at_ms -. t.read_ms <= longest_gap_ms in
        let in_a_row = if goes_on then t.in_a_row + 1 else 1 in
        let round =
          if in_a_row >= least_in_a_row then Some round else t.round
        in
        { read_ms = near.at_ms; in_a_row; round }

let heading t ~at_ms =
  match t.round with
  | Some { heading; until_ms } when at_ms < until_ms -> Some heading
  | Some _ | None -> None
