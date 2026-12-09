(* The icons are read; the one nearest the cursor, which stays at the frame's
   centre while the map moves under it, is taken when within the limits'
   reach. While it is more than on_icon_px off along an axis, the cursor moves
   that far in Fly_route.pulses (a map px is 3 px of the 1080p frame) and the
   icons are read again, at most [moves] moves. No icon within reach leaves the
   cursor where it is. *)

module Icons = Sv_readers.Map_pokecenter_icons

type game_steps = {
  icon_name : string;
  read_icons : unit -> Icons.icon list;
  move : Sv_rules.Fly_route.pulse list -> unit;
  log : string -> unit;
}

type offset = { east : float; north : float }
type limits = { reach_px : float; on_icon_px : float; moves : int }

let limits = { reach_px = 120.; on_icon_px = 5.; moves = 5 }

(* The map moves under a cursor fixed at the frame's centre; a map px at
   default zoom is 3 px of the 1080p frame (the fly places' 640-wide frame). *)
type cursor = { x : float; y : float; frame_px_per_map_px : float }

let cursor =
  {
    x = float_of_int Switch.Native_box.frame_width /. 2.;
    y = float_of_int Switch.Native_box.frame_height /. 2.;
    frame_px_per_map_px = 3.;
  }

let offset_of ({ x; y } : Icons.icon) =
  {
    east = (x -. cursor.x) /. cursor.frame_px_per_map_px;
    north = (cursor.y -. y) /. cursor.frame_px_per_map_px;
  }

let distance o = Float.hypot o.east o.north

let nearer best o =
  match best with
  | Some b when distance b <= distance o -> best
  | _ when distance o <= limits.reach_px -> Some o
  | _ -> best

let nearest icons =
  List.fold_left (fun best icon -> nearer best (offset_of icon)) None icons

let axis px = if Float.abs px <= limits.on_icon_px then 0. else px
let on_icon o = axis o.east = 0. && axis o.north = 0.

let pulses o =
  Sv_rules.Fly_route.pulses ~east_px:(axis o.east) ~north_px:(axis o.north)

let offset_text o =
  Printf.sprintf "%.0f px east, %.0f px north of the cursor" o.east o.north

let say steps text = steps.log ("SV fly: " ^ text)

let none_text steps =
  Printf.sprintf "no %s within %.0f px of the cursor." steps.icon_name
    limits.reach_px

let still_off_text steps o =
  Printf.sprintf "still off the %s after %d moves: %s." steps.icon_name
    limits.moves (offset_text o)

let rec go steps moved =
  match nearest (steps.read_icons ()) with
  | None -> say steps (none_text steps)
  | Some o when on_icon o ->
      say steps
        (Printf.sprintf "the cursor is on a %s, %s." steps.icon_name
           (offset_text o))
  | Some o when moved >= limits.moves -> say steps (still_off_text steps o)
  | Some o ->
      say steps
        (Printf.sprintf "moving onto the %s %s." steps.icon_name (offset_text o));
      steps.move (pulses o);
      go steps (moved + 1)

let run steps = go steps 0
