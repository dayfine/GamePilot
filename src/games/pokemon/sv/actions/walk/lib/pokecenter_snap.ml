(* The fork reads once, moves once for a time scaled from the distance and
   takes the nearest icon anywhere; its caller retries the whole fly. Here the
   nearest icon within the reach is moved onto in Fly_route.pulses (a map px is
   3 px of the 1080p frame), read again after each move, at most [moves]
   moves. With none within reach at the first read, the map is zoomed out one
   step and read; zoomed back in, where the pulses are measured, the cursor
   moves onto an icon found there. *)

module Icons = Sv_readers.Map_pokecenter_icons

type game_steps = {
  read_pokecenter_icons : unit -> Icons.icon list option;
  read_fast_travel_icons :
    unit -> Sv_readers.Map_fast_travel_icons.icon list option;
  move : Sv_rules.Fly_route.pulse list -> unit;
  zoom : Sv_rules.Action.map_zoom -> unit;
  log : string -> unit;
}

type outcome = Done | Map_closed

(* One kind of icon: its name for the log and its read. *)
type looked_for = {
  icon_name : string;
  read_icons : unit -> Icons.icon list option;
  move : Sv_rules.Fly_route.pulse list -> unit;
  zoom : Sv_rules.Action.map_zoom -> unit;
  log : string -> unit;
}

type offset = { east : float; north : float }

type limits = {
  reach_px : float;
  reach_share : float;
  on_icon_px : float;
  moves : int;
  zoomed_out_scale : float;
}

let limits =
  {
    reach_px = 120.;
    reach_share = 0.25;
    on_icon_px = 5.;
    moves = 5;
    zoomed_out_scale = 2.4;
  }

let reach ~move_px = Float.max limits.reach_px (limits.reach_share *. move_px)

(* The map moves under a cursor fixed at the frame's centre; a map px at
   default zoom is 3 px of the 1080p frame (the fly places' 640-wide frame). *)
type cursor = { x : float; y : float; frame_px_per_map_px : float }

let cursor =
  {
    x = float_of_int Switch.Native_box.frame_width /. 2.;
    y = float_of_int Switch.Native_box.frame_height /. 2.;
    frame_px_per_map_px = 3.;
  }

let offset_of ~scale ({ x; y } : Icons.icon) =
  {
    east = scale *. (x -. cursor.x) /. cursor.frame_px_per_map_px;
    north = scale *. (cursor.y -. y) /. cursor.frame_px_per_map_px;
  }

let distance o = Float.hypot o.east o.north

let nearer ~reach best o =
  match best with
  | Some b when distance b <= distance o -> best
  | _ when distance o <= reach -> Some o
  | _ -> best

let nearest_at ~scale ~reach icons =
  List.fold_left
    (fun best icon -> nearer ~reach best (offset_of ~scale icon))
    None icons

let nearest ~reach icons = nearest_at ~scale:1. ~reach icons

let nearest_zoomed_out ~reach icons =
  nearest_at ~scale:limits.zoomed_out_scale ~reach icons

let axis px = if Float.abs px <= limits.on_icon_px then 0. else px
let on_icon o = axis o.east = 0. && axis o.north = 0.

let pulses o =
  Sv_rules.Fly_route.pulses ~east_px:(axis o.east) ~north_px:(axis o.north)

let offset_text o =
  Printf.sprintf "%.0f px east, %.0f px north of the cursor" o.east o.north

let say steps text = steps.log ("SV fly: " ^ text)

let none_text steps ~reach =
  Printf.sprintf "no %s within %.0f px of the cursor." steps.icon_name reach

let still_off_text steps o =
  Printf.sprintf "still off the %s after %d moves: %s." steps.icon_name
    limits.moves (offset_text o)

let rec snap_nearest steps ~reach moved = function
  | None when moved = 0 -> look_wider steps ~reach
  | None ->
      say steps (none_text steps ~reach);
      Done
  | Some o when on_icon o ->
      say steps
        (Printf.sprintf "the cursor is on a %s, %s." steps.icon_name
           (offset_text o));
      Done
  | Some o when moved >= limits.moves ->
      say steps (still_off_text steps o);
      Done
  | Some o ->
      say steps
        (Printf.sprintf "moving onto the %s %s." steps.icon_name (offset_text o));
      move_onto steps o moved

and go steps ~reach moved =
  match steps.read_icons () with
  | None ->
      say steps "the map closed before the icons were read.";
      Map_closed
  | Some icons -> snap_nearest steps ~reach moved (nearest ~reach icons)

and move_onto steps o moved =
  steps.move (pulses o);
  go steps ~reach:(reach ~move_px:(distance o)) (moved + 1)

(* The fork's fly to the closest Center zooms out to find one it cannot see
   (PokemonSV_WorldNavigation.cpp); here zoomed back in, where the pulses are
   measured. *)
and look_wider steps ~reach =
  say steps (none_text steps ~reach ^ " Zooming out one step to look wider.");
  steps.zoom Zoom_out;
  match steps.read_icons () with
  | None ->
      say steps "the map closed while zoomed out; leaving the zoom.";
      Map_closed
  | Some icons ->
      let found = nearest_zoomed_out ~reach icons in
      steps.zoom Zoom_in;
      move_zoomed steps ~reach found

and move_zoomed steps ~reach = function
  | None ->
      say steps (none_text steps ~reach);
      Done
  | Some o ->
      say steps
        (Printf.sprintf "zoomed out, moving onto the %s %s." steps.icon_name
           (offset_text o));
      move_onto steps o 0

let looked_for (steps : game_steps) (flypoint : Sv_rules.Fly_route.flypoint) =
  let icon_name, read_icons =
    match flypoint with
    | Pokecenter -> ("Pokémon Center icon", steps.read_pokecenter_icons)
    | Fast_travel -> ("fast-travel icon", steps.read_fast_travel_icons)
  in
  let { move; zoom; log; _ } : game_steps = steps in
  { icon_name; read_icons; move; zoom; log }

let run steps ~flypoint ~move_px =
  go (looked_for steps flypoint) ~reach:(reach ~move_px) 0
