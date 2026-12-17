module World = Meadow_world

(* A battle's push: 1 to 3 s of running some way the ground allows. *)
let push_least = 1.
let push_spread = 2.
let push_tries = 8

(* Where a Pokémon fled from goes: out of the way. *)
let gone = { World.x = 1000.; y = 1000. }

let push w =
  List.iter
    (fun t ->
      if World.distance t.World.at w.World.player <= World.touch then
        t.at <- gone)
    w.World.things;
  let d = push_least +. Random.State.float w.World.rng push_spread in
  let rec go n =
    let h = Random.State.float w.World.rng (2. *. Meadow_geometry.half_turn) in
    let next = Meadow_geometry.(add w.World.player (scale d (dir h))) in
    if World.free w ~from:w.World.player next then w.World.player <- next
    else if n > 1 then go (n - 1)
  in
  go push_tries
