module Move_type = Sv_rules.Move_type

(* Offsets from the icon's top-left: a 9 px corner clear of the symbol, and the
   whole icon inside its rounded edge. *)
type geometry = { inset : int; corner : int; whole : int }

let geometry = { inset = 3; corner = 9; whole = 54 }

type limits = { min_symbol_spread : float; max_distance : float }

let limits = { min_symbol_spread = 45.; max_distance = 50. }

(* The icons' fill colours, from Packages' Resources/Pokemon/Types/Gen9. *)
let colour : Move_type.t -> Wire.rgb = function
  | Normal -> { r = 160.; g = 160.; b = 160. }
  | Fire -> { r = 228.; g = 40.; b = 40. }
  | Water -> { r = 40.; g = 128.; b = 236. }
  | Grass -> { r = 64.; g = 160.; b = 40. }
  | Electric -> { r = 252.; g = 192.; b = 0. }
  | Ice -> { r = 64.; g = 216.; b = 252. }
  | Fighting -> { r = 252.; g = 128.; b = 0. }
  | Poison -> { r = 144.; g = 64.; b = 204. }
  | Ground -> { r = 144.; g = 80.; b = 32. }
  | Flying -> { r = 128.; g = 184.; b = 240. }
  | Psychic -> { r = 240.; g = 64.; b = 120. }
  | Bug -> { r = 144.; g = 160.; b = 24. }
  | Rock -> { r = 176.; g = 168.; b = 128. }
  | Ghost -> { r = 112.; g = 64.; b = 112. }
  | Dragon -> { r = 80.; g = 92.; b = 224. }
  | Dark -> { r = 76.; g = 64.; b = 60. }
  | Steel -> { r = 96.; g = 160.; b = 184. }
  | Fairy -> { r = 240.; g = 112.; b = 240. }

let corner_id id = id ^ ".corner"
let whole_id id = id ^ ".icon"

let probes ~picture ~id ~x ~y =
  let at size : Switch.Native_box.t =
    { x = x + geometry.inset; y = y + geometry.inset; w = size; h = size }
  in
  Switch.Box_color.probe ~picture ~id:(corner_id id) (at geometry.corner)
  @ Switch.Box_color.probe ~picture ~id:(whole_id id) (at geometry.whole)

let read m ~id =
  match
    ( Switch.Box_color.read m (corner_id id),
      Switch.Box_color.read m (whole_id id) )
  with
  | Some corner, Some whole
    when Switch.Solid_color.sum whole.stddev >= limits.min_symbol_spread ->
      Some corner.mean
  | _ -> None

let shows t c = Switch.Solid_color.distance c (colour t) <= limits.max_distance
