(* GamePilot's own. The colour range, sizes and score bound come from the
   test's frames (Glaseado's runs): at 1080p badges score 0 to 55 (67
   shifted), anything else 91 or more (an Ice Tera raid's crystal 99, a scene's
   flash 92). The portrait's centre is a circle fitted to its red ring in four
   1080p captures: 23 px left of and above the badge's centre in each. *)

type icon = {
  x : float;
  y : float;
  bearing_deg : float;
  distance_px : float;
  score : float;
}

let template = "src/games/pokemon/sv/assets/templates/gym_badge_ice.png"
let id = "sv.minimap_gym_icon"

let box =
  Switch.Native_box.of_fractions
    { left = 0.8411; top = 0.7167; width = 0.1302; height = 0.2315 }

let centre_x = 1740.
let centre_y = 899.
let centre = (centre_x, centre_y)
let cyan = Switch.Find_probe.filter { min = 0xff00bed7; max = 0xff6effff }
let min_area = 150.
let min_side = 18.
let max_side = 45.
let max_score = 80.

(* The crop's size and fill, and the matcher's aspect and fill bounds. *)
let badge : Switch.Blob_template.t =
  {
    width = 33;
    height = 34;
    fill = 0.513369;
    aspect_lower = 0.7;
    aspect_upper = 1.4;
    fill_lower = 0.5;
    fill_upper = 1.3;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id box
    (Wire.Blob_find.params ~filters:[ cyan ] ~min_area
       ~min_size:(min_side, min_side) ~max_size:(max_side, max_side) ())

let is_badge = Switch.Blob_template.matches badge ~max_score
let half = 0.5
let portrait_offset = -23.
let full_turn = 360.

let icon_of (b : Wire.Blob_find.blob) score =
  let x = b.x +. (b.w *. half) +. portrait_offset
  and y = b.y +. (b.h *. half) +. portrait_offset in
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
         | Some s when is_badge b -> Some (icon_of b s)
         | _ -> None)
  |> List.sort (fun a b -> Float.compare a.score b.score)
  |> function
  | best :: _ -> Some best
  | [] -> None
