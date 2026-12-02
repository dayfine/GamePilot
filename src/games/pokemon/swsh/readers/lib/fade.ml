type t = None | Black | White

(* Check both top and bottom bands so SwSh's iris-wipe door transitions (pure
   black outer border closing inward) read as Black without needing the center
   circle to finish closing. *)
let top_box : Switch.Native_box.t = { x = 500; y = 20; w = 900; h = 40 }
let bot_box : Switch.Native_box.t = { x = 500; y = 1010; w = 900; h = 40 }
let top_id = "swsh.fade_top"
let bot_id = "swsh.fade_bot"
let max_black = 15.
let min_white = 235.
let max_spread = 12.

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:top_id top_box
  @ Switch.Box_color.probe ~picture ~id:bot_id bot_box

let is_solid (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_spread

let is_black (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r <= max_black && s.mean.g <= max_black
  && s.mean.b <= max_black

let is_white (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r >= min_white && s.mean.g >= min_white
  && s.mean.b >= min_white

let read m =
  match
    (Switch.Solid_color.stats m top_id, Switch.Solid_color.stats m bot_id)
  with
  | Some t, Some b when is_black t && is_black b -> Black
  | Some t, Some b when is_white t && is_white b -> White
  | _ -> None
