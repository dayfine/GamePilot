(* A place's point is in pixels of the map at its default zoom in a 640-wide
   frame (a third of 1080p's), where the map is centred on the cursor: the
   map's own coordinates are not known. The map opens on the player's region
   with the cursor on the player, so a fly within one region starts at the
   plan's [from] place; after a switch to another region's map the cursor sits
   on that region's anchor (Paldea's Great Crater), so the fly starts there
   instead. *)

type region = Paldea | Kitakami | Blueberry

let region_name = function
  | Paldea -> "paldea"
  | Kitakami -> "kitakami"
  | Blueberry -> "blueberry"

let region_of_name name =
  List.find_opt (fun r -> region_name r = name) [ Paldea; Kitakami; Blueberry ]

type point = { x : float; y : float }
type flypoint = Pokecenter | Fast_travel

let flypoint_name = function
  | Pokecenter -> "pokecenter"
  | Fast_travel -> "fast_travel"

let flypoint_of_name name =
  List.find_opt (fun f -> flypoint_name f = name) [ Pokecenter; Fast_travel ]

type place = {
  name : string;
  region : region;
  at : point option;
  flypoint : flypoint;
}

type pulse = { stick : float * float; hold_ms : int }

type t = {
  switch_to : region option;
  east_px : float;
  north_px : float;
  pulses : pulse list;
  snap_to : flypoint;
}

let ( let* ) = Result.bind

let point_of (p : place) =
  match p.at with
  | Some at -> Ok at
  | None -> Error (Printf.sprintf "%s has no measured map point." p.name)

let no_anchor region =
  Error
    (Printf.sprintf "%s has no anchor to fly from after a map switch."
       (region_name region))

let start ~from ~to_ ~anchor =
  let tagged switch_to p =
    Result.map (fun at -> (switch_to, at)) (point_of p)
  in
  match anchor with
  | _ when from.region = to_.region -> tagged None from
  | None -> no_anchor to_.region
  | Some anchor -> tagged (Some to_.region) anchor

(* A hold of [ms] moves the map [start_px + px_per_ms * ms] px at the default
   zoom: holds of 152, 302 and 460 ms moved it 48, 89 and 131 px, so a pulse is
   held at most the longest measured. *)
type hold_model = { start_px : float; px_per_ms : float }

let hold_model = { start_px = 7.; px_per_ms = 0.27 }
let pulse_max_ms = 460
let pulse_min_ms = 10
let arrive_px = 3.

let pulse_px ms =
  hold_model.start_px +. (hold_model.px_per_ms *. float_of_int ms)

let pulse_ms px =
  let ms = (px -. hold_model.start_px) /. hold_model.px_per_ms in
  max pulse_min_ms (Float.to_int (Float.round ms))

(* The cursor speeds up on a long hold, so one long hold misses a far place.
   The move is cut instead into pulses along x then y, each released before the
   next, so each starts from rest: [px] along one axis in equal pulses of at
   most [pulse_max_ms]; an axis under 3 px gets none. *)
let axis_pulses ~stick px =
  let length = Float.abs px in
  if length < arrive_px then []
  else
    let count = Float.to_int (Float.ceil (length /. pulse_px pulse_max_ms)) in
    let hold_ms = pulse_ms (length /. float_of_int count) in
    let sign = if px < 0. then -1. else 1. in
    let x, y = stick in
    List.init count (fun _ -> { stick = (sign *. x, sign *. y); hold_ms })

let pulses ~east_px ~north_px =
  axis_pulses ~stick:(1., 0.) east_px @ axis_pulses ~stick:(0., 1.) north_px

let plan ~from ~to_ ~anchor =
  let* switch_to, start = start ~from ~to_ ~anchor in
  let* target = point_of to_ in
  let east_px = target.x -. start.x and north_px = target.y -. start.y in
  Ok
    {
      switch_to;
      east_px;
      north_px;
      pulses = pulses ~east_px ~north_px;
      snap_to = to_.flypoint;
    }

let axis_text ~positive ~negative ~stick px =
  match axis_pulses ~stick px with
  | [] -> None
  | p :: _ as along ->
      Some
        (Printf.sprintf "%d x %d ms %s" (List.length along) p.hold_ms
           (if px < 0. then negative else positive))

let pulse_text ~east_px ~north_px =
  match
    List.filter_map Fun.id
      [
        axis_text ~positive:"east" ~negative:"west" ~stick:(1., 0.) east_px;
        axis_text ~positive:"north" ~negative:"south" ~stick:(0., 1.) north_px;
      ]
  with
  | [] -> "no pulse"
  | texts -> String.concat ", " texts

let to_string { switch_to; east_px; north_px; pulses = _; snap_to = _ } =
  let move =
    Printf.sprintf "cursor %.0f px east, %.0f px north (%s)" east_px north_px
      (pulse_text ~east_px ~north_px)
  in
  match switch_to with
  | None -> move
  | Some region -> Printf.sprintf "map %s, %s" (region_name region) move
