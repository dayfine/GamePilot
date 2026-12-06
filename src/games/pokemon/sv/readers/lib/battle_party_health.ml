let rows = 6
let bar_x = 106
let bar_w = 8
let bar_y0 = 238
let bar_h = 24
let row_pitch = 126
let id slot = Printf.sprintf "sv.battle_party_hp.%d" slot

let bar slot : Switch.Native_box.t =
  { x = bar_x; y = bar_y0 + (slot * row_pitch); w = bar_w; h = bar_h }

let probes ~picture =
  List.concat
    (List.init rows (fun slot ->
         Switch.Box_color.probe ~picture ~id:(id slot) (bar slot)))

(* The fill is green (34, 222, 31), yellow or red; the empty bar reads at most
   (83, 86, 51), whose channels lie within 55 of each other. *)
let fill_brightest_min = 150.
let fill_spread_min = 100.

let filled (c : Wire.rgb) =
  let hi = Float.max c.r (Float.max c.g c.b)
  and lo = Float.min c.r (Float.min c.g c.b) in
  hi >= fill_brightest_min && hi -. lo >= fill_spread_min

let able m slot =
  match Switch.Box_color.read m (id slot) with
  | Some s -> filled s.mean
  | None -> false

let pick m ~bench ~preferred =
  if preferred >= bench && able m preferred then Some preferred
  else
    List.find_opt
      (fun slot -> slot >= bench && able m slot)
      (List.init rows Fun.id)
