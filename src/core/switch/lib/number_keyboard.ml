let prefix = "number_keyboard"
let ok_id = prefix ^ ".ok"
let keys_box : Native_box.t = { x = 540; y = 580; w = 820; h = 380 }
let ok_box : Native_box.t = { x = 1420; y = 880; w = 110; h = 40 }

let probes ~picture =
  Option.fold ~none:[]
    ~some:(fun box -> Keyboard_theme.probes ~prefix ~box)
    (Native_box.probe_box ~picture keys_box)
  @ Box_color.probe ~picture ~id:ok_id ok_box

let shown m = Keyboard_theme.keys_shown ~prefix m

(* On the dark theme the digit keys read (86, 86, 84), their gaps (75, 75, 75),
   and the strip below "OK" (99, 101, 98) empty and (0, 255, 207) with a digit
   typed. The light theme's OK key is assumed the same teal, not measured. *)
type teal = {
  max_red : float;
  min_green : float;
  min_blue : float;
  max_spread : float;
}

let teal =
  { max_red = 60.; min_green = 200.; min_blue = 160.; max_spread = 30. }

let is_teal (s : Box_color.stats) =
  Solid_color.sum s.stddev <= teal.max_spread
  && s.mean.r <= teal.max_red && s.mean.g >= teal.min_green
  && s.mean.b >= teal.min_blue

let ok_lit m =
  shown m && Option.fold ~none:false ~some:is_teal (Box_color.read m ok_id)
