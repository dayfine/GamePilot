open Standout_shapes

type size = {
  least_aspect : float;
  least_px : float;  (** pixels of the colour, in the 1920x1080 frame *)
}

(* A wing seen edge-on is narrow; so are a light beam's pieces, which are
   small. *)
let sizes =
  [
    { least_aspect = 0.5; least_px = 600. };
    { least_aspect = 0.3; least_px = 1200. };
  ]

let widest = 3.
let least_height = 24.
let least_width = 20.
let least_solid = 0.25
let fits ~w ~h ~px size = w /. h >= size.least_aspect && px >= size.least_px

let whole box px =
  let w = width box and h = height box in
  List.exists (fits ~w ~h ~px) sizes
  && w /. h <= widest
  && h >= least_height && w >= least_width
  && px /. (w *. h) >= least_solid
  && Standout_place.possible box

let body ~reds pieces =
  let px = pixels_of_all pieces in
  match pieces with
  | [] -> None
  | first :: rest ->
      let box = box_around first rest in
      if whole box px && not (Player_parts.is_pack ~reds box) then Some box
      else None

let seen blobs =
  let reds = List.filter Standout_colours.(among [ Red; Pink ]) blobs in
  light_violets blobs |> List.filter_map (body ~reds)

(* Nothing is measured round it. *)
let sighting b : Overworld_pokemon.sighting =
  { x = b.left; y = b.top; w = width b; h = height b; grass = 0. }

let box_at (s : Overworld_pokemon.sighting) =
  { left = s.x; right = s.x +. s.w; top = s.y; bottom = s.y +. s.h }
