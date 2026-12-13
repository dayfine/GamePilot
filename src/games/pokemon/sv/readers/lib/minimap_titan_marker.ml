(* GamePilot's own. The hexagon's orange is lighter than the destination
   marker's (green 132 to 149 against 114 to 125 at 1080p), so the filter
   leaves that marker out. The quest's icon, a green ring, sits under the
   hexagon's tip, its centre 43 px below the hexagon's. *)

let template = "src/games/pokemon/sv/assets/templates/titan_marker.png"
let id = "sv.minimap_titan_marker"
let box = Minimap_destination_marker.box
let centre_x, centre_y = Minimap_gym_icon.centre
let orange = Switch.Find_probe.filter { min = 0xffe4800a; max = 0xffff9e48 }
let min_area = 300.
let min_side = 22.
let max_side = 60.
let max_score = 1000.

let hexagon : Switch.Blob_template.t =
  {
    width = 44;
    height = 49;
    fill = 0.65167;
    aspect_lower = 0.5;
    aspect_upper = 2.0;
    fill_lower = 0.45;
    fill_upper = 1.3;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id box
    (Wire.Blob_find.params ~filters:[ orange ] ~min_area
       ~min_size:(min_side, min_side) ~max_size:(max_side, max_side) ())

(* The player's own arrow at the minimap's centre is orange too (it read as a
   marker 60 px behind the player, 16.02 testing-4): a blob centred within
   this of the centre is not the hexagon. *)
let own_arrow_px = 30.

let away_from_centre (b : Wire.Blob_find.blob) =
  Float.hypot (b.x +. (b.w /. 2.) -. centre_x) (b.y +. (b.h /. 2.) -. centre_y)
  > own_arrow_px

let is_marker b =
  away_from_centre b && Switch.Blob_template.matches hexagon ~max_score b

let half = 0.5
let icon_below = 43.
let full_turn = 360.

let icon_of (b : Wire.Blob_find.blob) score : Minimap_gym_icon.icon =
  let x = b.x +. (b.w *. half) and y = b.y +. (b.h *. half) +. icon_below in
  let dx = x -. centre_x and dy = y -. centre_y in
  let deg = Float.atan2 dx (-.dy) *. full_turn /. (2. *. Float.pi) in
  {
    x;
    y;
    bearing_deg = Float.rem (deg +. full_turn) full_turn;
    distance_px = Float.hypot dx dy;
    score;
  }

let read m =
  Switch.Find_probe.read m id
  |> List.filter_map (fun (b : Wire.Blob_find.blob) ->
         match b.score with
         | Some s when is_marker b -> Some (icon_of b s)
         | _ -> None)
  |> List.sort (fun (a : Minimap_gym_icon.icon) b ->
         Float.compare a.score b.score)
  |> function
  | best :: _ -> Some best
  | [] -> None
