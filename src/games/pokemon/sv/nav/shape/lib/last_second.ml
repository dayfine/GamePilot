type look = { seen : Seen_points.t; ground : Ground_points.point list option }
type t = look list

let nothing = []
let kept_ms = 1_000.
let same_picture_ms = 1.

(* The camera turns too much over a longer one to tell how it moved. *)
let longest_gap_ms = 500.

(* Between the newer picture of one and the older picture of the next. *)
let gap_ms (newer : Seen_points.t) (older : Seen_points.t) =
  newer.t_ms -. newer.dt_ms -. older.t_ms

let follows newer older =
  let gap = gap_ms newer older in
  gap > -.same_picture_ms && gap <= longest_gap_ms

let add ~camera_at (looks : t) (seen : Seen_points.t) =
  let recent =
    match looks with
    | last :: _ when follows seen last.seen ->
        List.filter (fun l -> seen.t_ms -. l.seen.t_ms <= kept_ms) looks
    | _ -> []
  in
  { seen; ground = Ground_points.of_seen ~camera_at seen } :: recent

(* Where the player was and which way the view looked, in the newest view. *)
type stand = { turn : float; at_right : float; at_ahead : float }

let here = { turn = 0.; at_right = 0.; at_ahead = 0. }

let placed s right ahead =
  let c = cos s.turn and k = sin s.turn in
  ( (right *. c) +. (ahead *. k) +. s.at_right,
    (ahead *. c) -. (right *. k) +. s.at_ahead )

let back s ~turn (right, ahead) =
  let at_right, at_ahead = placed s (-.right) (-.ahead) in
  { turn = s.turn -. turn; at_right; at_ahead }

let before s (seen : Seen_points.t) = back s ~turn:seen.move.turn seen.ran

(* Over a gap between two looks the player moved as in the two, on average. *)
let over_gap s newer older =
  let ms = Float.max 0. (gap_ms newer older) in
  let share (seen : Seen_points.t) = ms /. seen.dt_ms /. 2. in
  let sum of_look =
    (of_look newer *. share newer) +. (of_look older *. share older)
  in
  back s
    ~turn:(sum (fun seen -> seen.move.turn))
    (sum (fun seen -> fst seen.ran), sum (fun seen -> snd seen.ran))

module Cells = Map.Make (struct
  type t = int * int

  let compare = compare
end)

let cell_size = 0.3
let compared_within = 1.6

let heights points =
  let cell v = int_of_float (Float.floor (v /. cell_size)) in
  List.fold_left
    (fun cells (p : Ground_points.point) ->
      if Float.hypot p.right p.ahead < compared_within then
        Cells.add_to_list (cell p.right, cell p.ahead) p.rise cells
      else cells)
    Cells.empty points
  |> Cells.filter_map (fun _ -> Middle_value.median)

let least_shared = 4
let both _ a b = match (a, b) with Some a, Some b -> Some (a -. b) | _ -> None
let raised by (p : Ground_points.point) = { p with rise = p.rise +. by }

let raised_to first points =
  let shared = Cells.merge both first (heights points) in
  if Cells.cardinal shared < least_shared then None
  else
    Middle_value.median (List.map snd (Cells.bindings shared))
    |> Option.map (fun by -> List.map (raised by) points)

let moved stand (p : Ground_points.point) =
  let right, ahead = placed stand p.right p.ahead in
  { p with right; ahead }

type joined = {
  stand : stand;
  newer : Seen_points.t option;
  first : float Cells.t option;
  laid : Ground_points.point list list;
}

let join so_far look =
  let seen_from =
    Option.fold ~none:so_far.stand
      ~some:(fun newer -> over_gap so_far.stand newer look.seen)
      so_far.newer
  in
  let stand = before seen_from look.seen and newer = Some look.seen in
  match look.ground with
  | None -> { so_far with stand; newer }
  | Some ground -> (
      let points = List.map (moved seen_from) ground in
      match so_far.first with
      | None ->
          { stand; newer; first = Some (heights points); laid = [ points ] }
      | Some first ->
          let raised = Option.to_list (raised_to first points) in
          { so_far with stand; newer; laid = raised @ so_far.laid })

let points looks =
  let all =
    List.fold_left join
      { stand = here; newer = None; first = None; laid = [] }
      looks
  in
  List.concat all.laid
