type t = { pos : float; vel : float; pp : float; pv : float; vv : float }

(* Nothing walks faster: 1.5 times the player's run. *)
let max_speed = 1.5

(* How fast a Pokémon's speed may change: a walk starts, stops or turns into a
   charge within about a second. *)
let accel = 2.0

(* A new track's speed is unknown, up to a Pokémon's walk. *)
let start_vv = (max_speed /. 2.) ** 2.
let fresh pos var = { pos; vel = 0.; pp = var; pv = 0.; vv = start_vv }

(* Powers and halves of the constant-speed model's noise. *)
let cube = 3.
let fourth = 4.
let half = 2.

let predict ~dt x =
  let q = accel *. accel in
  {
    pos = x.pos +. (x.vel *. dt);
    vel = x.vel;
    pp =
      x.pp
      +. (dt *. ((half *. x.pv) +. (dt *. x.vv)))
      +. (q *. (dt ** fourth) /. fourth);
    pv = x.pv +. (dt *. x.vv) +. (q *. (dt ** cube) /. half);
    vv = x.vv +. (q *. dt *. dt);
  }

let clamp v = Float.max (-.max_speed) (Float.min max_speed v)

(* This many standard deviations off the prediction, a Pokémon changed pace: a
   standing one started a charge. *)
let manoeuvre_sigmas = 3.

let update x z var =
  let s0 = x.pp +. var in
  let x =
    if Float.abs (z -. x.pos) > manoeuvre_sigmas *. sqrt s0 then
      { x with vv = Float.max x.vv start_vv; pv = 0. }
    else x
  in
  let s = x.pp +. var in
  let k1 = x.pp /. s and k2 = x.pv /. s and y = z -. x.pos in
  {
    pos = x.pos +. (k1 *. y);
    vel = clamp (x.vel +. (k2 *. y));
    pp = (1. -. k1) *. x.pp;
    pv = (1. -. k1) *. x.pv;
    vv = x.vv -. (k2 *. x.pv);
  }

let turned ~c ~s a b =
  let c2 = c *. c and s2 = s *. s in
  let mixed f = (c2 *. f a) +. (s2 *. f b) in
  let mixed_other f = (s2 *. f a) +. (c2 *. f b) in
  ( {
      pos = (c *. a.pos) +. (s *. b.pos);
      vel = (c *. a.vel) +. (s *. b.vel);
      pp = mixed (fun x -> x.pp);
      pv = mixed (fun x -> x.pv);
      vv = mixed (fun x -> x.vv);
    },
    {
      pos = (c *. b.pos) -. (s *. a.pos);
      vel = (c *. b.vel) -. (s *. a.vel);
      pp = mixed_other (fun x -> x.pp);
      pv = mixed_other (fun x -> x.pv);
      vv = mixed_other (fun x -> x.vv);
    } )
