type width = { t_ms : float; px : float }
type t = { widths : width list; tilt : float option }

let unread = { widths = []; tilt = None }
let tilt t = t.tilt

(* The pack's width in pixels at a depth of one second of running. Width times
   depth is the same at every tilt. *)
let width_at_one_second = 48.

(* The tilts the camera's table covers. Lower or higher ones read as its ends. *)
let lowest = -10.
let highest = 43.

let depth tilt =
  let view = Tilted_camera.view ~tilt in
  let down = Overworld_camera.radians tilt in
  (view.behind *. cos down) +. (view.height *. sin down)

(* The camera stands farther off the more it looks down, so halving finds it. *)
let tilt_for px =
  let near_enough = 0.1 and wanted = width_at_one_second /. px in
  let rec halve low high =
    let middle = (low +. high) /. 2. in
    if high -. low < near_enough then middle
    else if depth middle < wanted then halve middle high
    else halve low middle
  in
  halve lowest highest

let kept_ms = 1050.

(* Two readings this close together are of one picture. *)
let same_picture_ms = 20.
let fewest = 3

(* Fewer than this change a tilt once read only when they agree: beside a red
   Pokémon the pack reads too wide, and two such widths are no tilt. *)
let fewest_unlike = 5

(* The most, in pixels, that widths which agree lie apart. *)
let alike = 10.

let middle widths =
  let sorted = List.sort Float.compare (List.map (fun w -> w.px) widths) in
  List.nth_opt sorted (List.length sorted / 2)

let agree widths =
  let px = List.map (fun w -> w.px) widths in
  let least = List.fold_left Float.min infinity px in
  List.for_all (fun px -> px -. least <= alike) px

let added widths ~t_ms px =
  match widths with
  | last :: _ when t_ms -. last.t_ms < same_picture_ms -> widths
  | _ -> { t_ms; px } :: widths

let seen t ~t_ms width =
  let recent = List.filter (fun w -> t_ms -. w.t_ms < kept_ms) t.widths in
  let widths = Option.fold ~none:recent ~some:(added recent ~t_ms) width in
  let trusted =
    Option.is_none t.tilt || List.length widths >= fewest_unlike || agree widths
  in
  if List.length widths < fewest || not trusted then { t with widths }
  else { widths; tilt = Option.map tilt_for (middle widths) }
