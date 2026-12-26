type runner = {
  from : Overworld_camera.pokemon;
  held : float;
  turn : float -> after:float -> float;
}

(* A battle begins with the middles about 0.2 apart. ASSUMED: the Pokémon runs
   straight at the player all the time, at [speed] of the player's own; a faster
   one catches every walk. *)
type chase = {
  speed : float;
  lag_s : float;  (** from the mark to the new stick *)
  lasts_s : float;
  need : float;  (** a battle's distance and the reader's error *)
}

let chase = { speed = 0.9; lag_s = 0.3; lasts_s = 2.; need = 0.3 }
let step_s = 0.05
let radians = Overworld_camera.radians

(* One step: the walk along its heading, the Pokémon at where the walk is. *)
let step ~speed ~deg ((x, y), (px, py)) =
  let a = radians deg in
  let x = x +. (cos a *. step_s) and y = y +. (sin a *. step_s) in
  let dx = x -. px and dy = y -. py in
  let reach = speed *. step_s /. Float.max step_s (Float.hypot dx dy) in
  ((x, y), (px +. (dx *. reach), py +. (dy *. reach)))

let apart ((x, y), (px, py)) = Float.hypot (x -. px) (y -. py)

(* When the middles are nearer than [need], the Pokémon running at [speed]. *)
let nearer_s runner deg ~speed ~need =
  let rec run at places =
    if at >= chase.lasts_s then Float.infinity
    else if apart places < need then at
    else
      let now =
        if at < chase.lag_s then runner.held
        else runner.turn deg ~after:(at -. chase.lag_s)
      in
      run (at +. step_s) (step ~speed ~deg:now places)
  in
  run 0. ((0., 0.), (runner.from.ahead, runner.from.side))

let contact_s = nearer_s ~speed:chase.speed ~need:chase.need
let clears runner deg = contact_s runner deg = Float.infinity

let clears_standing runner deg =
  nearer_s runner deg ~speed:0. ~need:Dodge_ways.clearance = Float.infinity
