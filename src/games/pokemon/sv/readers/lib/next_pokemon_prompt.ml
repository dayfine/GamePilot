(* The box is right-aligned at x 1632, row 0 at y 570 to 648 and row 1 at
   y 650 to 736. Strips (1080p) on the prompt's bars, right of the longest text seen
   ("Keep current Pokémon" ends near x 1580) and clear of each row's text
   vertically; and one right of the box, where longer menus go on. *)
let row_strips : Switch.Native_box.t list =
  [
    { x = 1585; y = 576; w = 25; h = 16 }; { x = 1585; y = 708; w = 25; h = 14 };
  ]

let beside : Switch.Native_box.t = { x = 1660; y = 700; w = 40; h = 30 }
let row_id i = Printf.sprintf "sv.next_pokemon_prompt.row%d" i
let beside_id = "sv.next_pokemon_prompt.beside"

let probes ~picture =
  List.concat
    (List.mapi
       (fun i strip -> Switch.Box_color.probe ~picture ~id:(row_id i) strip)
       row_strips)
  @ Switch.Box_color.probe ~picture ~id:beside_id beside

type limits = {
  red_min : float;
  green_lo : float;
  green_hi : float;
  blue_max : float;
  max_spread : float;
}

let limits =
  {
    red_min = 200.;
    green_lo = 150.;
    green_hi = 250.;
    blue_max = 40.;
    max_spread = 20.;
  }

let lit (s : Switch.Solid_color.stats) =
  s.mean.r >= limits.red_min
  && s.mean.g >= limits.green_lo
  && s.mean.g <= limits.green_hi
  && s.mean.b <= limits.blue_max
  && Switch.Solid_color.sum s.stddev <= limits.max_spread

let row_stats m i = Switch.Solid_color.stats m (row_id i)
let beside_stats m = Switch.Solid_color.stats m beside_id
let menu_beside s = Menu_colors.yellow s || Menu_colors.light_grey s

let row_reading s =
  if lit s then Menu_colors.Lit
  else if Menu_colors.light_grey s then Dark
  else Other

let read m =
  match (row_stats m 0, row_stats m 1, beside_stats m) with
  | Some r0, Some r1, Some b when not (menu_beside b) ->
      Menu_colors.only_lit [ row_reading r0; row_reading r1 ]
  | _ -> None
