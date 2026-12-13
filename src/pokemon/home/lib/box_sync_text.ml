let unsaved = "; Pokémon HOME left open, unsaved"

let both_empty ~home_box ~game_box =
  Printf.sprintf "HOME box %d and game box %d are both empty%s" home_box
    game_box unsaved

let both_hold ~home_box ~game_box =
  Printf.sprintf
    "game box %d is not empty before deposit and HOME box %d holds Pokémon \
     too%s"
    game_box home_box unsaved

let already_deposited ~home_box ~game_box ~nth ~count =
  Printf.sprintf
    "HOME %d has nothing left to move and game box %d holds Pokémon: already \
     deposited (%d/%d)."
    home_box game_box nth count

let deposited ~home_box ~game_box ~nth ~count =
  Printf.sprintf "Deposited HOME %d -> game box %d (%d/%d)." home_box game_box
    nth count

let returned ~home_box ~game_box ~nth ~count =
  Printf.sprintf "Returned game box %d -> HOME %d (%d/%d)." game_box home_box
    nth count

let nothing_deposited next =
  "Nothing deposited: every game box holds its HOME box already; " ^ next
