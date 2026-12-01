let title_template =
  "src/games/pokemon/sv/assets/new-game/switch-home-title-violet-zh-Hant.png"

let title_id = "sv.home_title"
let probes ~title = [ Switch.Home_title.probe title_id title ]
let on_violet_tile m = Switch.Home_title.shows m title_id

let tile_color : Switch.Home_screen.tile_color =
  let red_lo = 80 and red_hi = 200 and green_hi = 100 in
  let blue_lo = 150 and channel_max = 255 in
  { min = (red_lo, 0, blue_lo); max = (red_hi, green_hi, channel_max) }
