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

type hold_model = { px_per_ms : float; step_px : float }

let hold_model = { px_per_ms = 0.30; step_px = 10. }

let moved_px ~hold_ms =
  let px = hold_model.px_per_ms *. float_of_int hold_ms in
  hold_model.step_px *. Float.round (px /. hold_model.step_px)

let hold_ms ~px =
  let steps = Float.round (Float.abs px /. hold_model.step_px) in
  Float.to_int
    (Float.round (steps *. hold_model.step_px /. hold_model.px_per_ms))

(* The cursor keeps its speed however long the stick is held and stops on
   release, so each axis is one hold; an axis under half a step holds
   nothing. *)
let axis_pulses ~stick px =
  match hold_ms ~px with
  | 0 -> []
  | hold_ms ->
      let sign = if px < 0. then -1. else 1. in
      let x, y = stick in
      [ { stick = (sign *. x, sign *. y); hold_ms } ]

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
