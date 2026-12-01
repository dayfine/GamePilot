type game = Scarlet | Violet

let slug = function Scarlet -> "scarlet" | Violet -> "violet"

let title_template g =
  Printf.sprintf
    "src/games/pokemon/sv/assets/new-game/switch-home-title-%s-zh-Hant.png"
    (slug g)

let title_id g = "sv.home_title_" ^ slug g
let probes g ~title = [ Switch.Home_title.probe (title_id g) title ]
let on_tile g m = Switch.Home_title.shows m (title_id g)
let channel_max = 255
let green_hi = 100

let tile_color : game -> Switch.Home_screen.tile_color = function
  | Scarlet ->
      let red_lo = 150 and blue_hi = 120 in
      { min = (red_lo, 0, 0); max = (channel_max, green_hi, blue_hi) }
  | Violet ->
      let red_lo = 80 and red_hi = 200 and blue_lo = 150 in
      { min = (red_lo, 0, blue_lo); max = (red_hi, green_hi, channel_max) }
