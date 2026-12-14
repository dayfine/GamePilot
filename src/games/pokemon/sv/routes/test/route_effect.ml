(* What a waypoint route does on its map, reduced to what a walk acts on: where
   it starts, the waypoints it walks in order (name, pin, stop radius), where it
   ends, its length in map px and each leg's compass heading (from [start] when
   the plan gives one, else from the first waypoint). Two routes with the same
   effect walk the same way, however the plan wrote them. Test support, kept
   small to merge with a barrage's Step_effect into one effect helper. *)

module Walk = Sv_rules.Walk_args

type waypoint = { name : string; x : float; y : float; radius : float }

type t = {
  map : string;
  start : (float * float) option;
  waypoints : waypoint list;
  end_point : float * float;
  length_px : float;
  headings_deg : float list;
}

let pin (w : Walk.waypoint) = (w.pin.x, w.pin.y)

let legs points =
  match points with
  | [] -> []
  | first :: rest ->
      List.rev
        (snd
           (List.fold_left
              (fun (from, acc) next -> (next, (from, next) :: acc))
              (first, []) rest))

(* North-up map, y growing south: 0 is north, 90 east. *)
let heading ((x0, y0), (x1, y1)) =
  let deg = Float.atan2 (x1 -. x0) (y0 -. y1) *. 180. /. Float.pi in
  Float.rem (deg +. 360.) 360.

let length ((x0, y0), (x1, y1)) = Float.hypot (x1 -. x0) (y1 -. y0)

let of_route (r : Walk.route) =
  let pins = List.map pin r.waypoints in
  let start = Option.map (fun (p : Walk.point) -> (p.x, p.y)) r.start in
  let legs = legs (Option.to_list start @ pins) in
  {
    map = r.map;
    start;
    waypoints =
      List.map
        (fun (w : Walk.waypoint) ->
          { name = w.name; x = w.pin.x; y = w.pin.y; radius = w.stop_radius })
        r.waypoints;
    end_point = List.nth pins (List.length pins - 1);
    length_px = List.fold_left (fun sum leg -> sum +. length leg) 0. legs;
    headings_deg = List.map heading legs;
  }

let to_string e =
  Printf.sprintf "%s: %d waypoints to (%.0f, %.0f), %.1f px, headings [%s]"
    e.map (List.length e.waypoints) (fst e.end_point) (snd e.end_point)
    e.length_px
    (String.concat "; " (List.map (Printf.sprintf "%.1f") e.headings_deg))
