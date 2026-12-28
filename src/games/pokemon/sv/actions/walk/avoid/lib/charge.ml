type runner = {
  from : Overworld_camera.pokemon;
  held : float;
  turn : float -> after:float -> float;
}

(* ASSUMED: the Pokémon runs straight at the player all the time, at [speed] of
   the player's own. One run measured 1.3; the turns are planned for a slower
   one, as few clear one that fast. *)
type chase = {
  speed : float;
  lag_s : float;  (** from the mark to the new stick *)
  lasts_s : float;
}

let chase = { speed = 0.9; lag_s = 0.3; lasts_s = 2. }

(* Centres this near, in seconds of running: a battle starts. *)
let contact = 0.35
let step_s = 0.05
let radians = Overworld_camera.radians

(* One step: the walk along its heading, the Pokémon at where the walk is. *)
let step ~deg ((x, y), (px, py)) =
  let a = radians deg in
  let x = x +. (cos a *. step_s) and y = y +. (sin a *. step_s) in
  let dx = x -. px and dy = y -. py in
  let reach = chase.speed *. step_s /. Float.max step_s (Float.hypot dx dy) in
  ((x, y), (px +. (dx *. reach), py +. (dy *. reach)))

let apart ((x, y), (px, py)) = Float.hypot (x -. px) (y -. py)

let contact_s runner deg =
  let rec run at places =
    if at >= chase.lasts_s then Float.infinity
    else if apart places < contact then at
    else
      let now =
        if at < chase.lag_s then runner.held
        else runner.turn deg ~after:(at -. chase.lag_s)
      in
      run (at +. step_s) (step ~deg:now places)
  in
  run 0. ((0., 0.), (runner.from.ahead, runner.from.side))

let clears runner deg = contact_s runner deg = Float.infinity
