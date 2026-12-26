open Standout_shapes

let half = 0.5

(* The player runs in the middle of the screen, in every stride and turn. *)
let player = { left = 850.; right = 1070.; top = 520.; bottom = 1000. }

(* The player's own middle alone, from the hair down: lit from a hall's lamps
   the hair is yellow, and the pack may have any colour. *)
let players_middle = { player with left = 905.; right = 1015.; top = 490. }
let beside_player = closer_than 0. player

let inside player b =
  let cx = (b.left +. b.right) *. half and cy = (b.top +. b.bottom) *. half in
  cx >= player.left && cx <= player.right && cy >= player.top
  && cy <= player.bottom

(* Cut off by the top of the picture, or a sliver at its left edge. *)
let edge_px = 4.
let sliver_px = 25.
let cut_off b = b.top < edge_px || (b.left < edge_px && width b < sliver_px)

(* What stands this low on the screen is near, and a near Pokémon is taller: it
   is a companion's shoe, leg or pack. *)
type low = { feet : float; at_least : float }

let lows = [ { feet = 650.; at_least = 60. }; { feet = 750.; at_least = 130. } ]

let part_of_a_person b =
  List.exists (fun l -> b.bottom >= l.feet && height b < l.at_least) lows

let in_open player b = not (inside player b || cut_off b)
let possible_but_low = in_open player
let beside_players_middle = in_open players_middle
let clear player b = in_open player b && not (part_of_a_person b)
let possible = clear player
let possible_beside_player = clear players_middle

(* What reaches the picture's lower edge is beside the player's feet or behind
   them, where a hall's painted floor is: nothing ahead that is half hidden. *)
let picture_bottom = 1080.
let feet_shown b = b.bottom < picture_bottom -. edge_px

(* The hair and the pack, which may be yellow, have their middle above this row
   at every tilt of the camera. Below it are the trousers. *)
let legs_top = 760.

let behind_players_legs b =
  inside players_middle b
  && (b.top +. b.bottom) *. half > legs_top
  && not (cut_off b)
