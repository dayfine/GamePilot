type kind = Wild | Static | Gift | Egg_held | Egg_pickup | One_shot

let wild = 12
let reset = 25
let egg_held = 99
let egg_pickup = 20

let of_kind = function
  | Wild -> wild
  | Static | Gift -> reset
  | Egg_held -> egg_held
  | Egg_pickup -> egg_pickup
  | One_shot -> 1
