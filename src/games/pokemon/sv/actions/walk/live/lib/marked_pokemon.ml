(* The mark stands over its Pokémon's head, off its middle by less than this
   share of its width. *)
let over_head = 0.75
let half_turn_deg = 180.
let centre_x = Sv_rules.Camera_focal.full_hd_width_px /. 2.

let bearing mark =
  let x, _ = Sv_readers.Alert_mark.centre mark in
  atan ((x -. centre_x) /. Sv_rules.Camera_focal.full_hd_px)
  *. half_turn_deg /. Float.pi

let under (mark : Sv_readers.Alert_mark.mark) pokemon =
  let x, y = Sv_readers.Alert_mark.centre mark in
  let aside (s : Sv_readers.Overworld_pokemon.sighting) =
    Float.abs (fst (Sv_readers.Overworld_pokemon.feet s) -. x)
  in
  let below (s : Sv_readers.Overworld_pokemon.sighting) =
    aside s <= over_head *. s.w && snd (Sv_readers.Overworld_pokemon.feet s) > y
  in
  List.filter below pokemon
  |> List.sort (fun a b -> Float.compare (aside a) (aside b))
  |> function
  | s :: _ -> Some s
  | [] -> None

(* A "?" is as large over every Pokémon, so its size tells how deep in the view
   it hangs: the root of its hook's box times that depth, in pixels times seconds
   of running. The root, as a mark that opens is tall and narrow. *)
let mark_depth = 60.

let by_size ~tilt x (mark : Sv_readers.Curious_mark.mark) =
  Tilted_camera.at_depth ~tilt x (mark_depth /. sqrt (mark.w *. mark.h))

(* A "?" with no Pokémon read under it stands over a small one, whose feet are
   about the hook's height under it: the reader misses the smallest and the
   palest. With the camera level that row is near the horizon or over it, which
   tells a place far off or none: only there the mark's own size tells the
   distance. In seconds of running ahead. *)
let told_by_feet = 2.

let under_curious ?downhill ~tilt pokemon (mark : Sv_readers.Curious_mark.mark)
    =
  let x, _ = Sv_readers.Curious_mark.centre mark in
  let read (s : Sv_readers.Overworld_pokemon.sighting) =
    let middle, bottom = Sv_readers.Overworld_pokemon.feet s in
    Float.abs (middle -. x) <= (over_head *. s.w) +. mark.w && bottom > mark.y
  in
  if List.exists read pokemon then None
  else
    let by_size = by_size ~tilt x mark in
    match
      Tilted_camera.on_ground ?downhill ~tilt (x, mark.y +. (2. *. mark.h))
    with
    | Some by_feet when by_feet.ahead <= told_by_feet -> Some by_feet
    | Some _ | None -> Some by_size
