module Place = Octopath0_readers.Field_place

type game_steps = {
  field : Place.t Game_screen.game_steps;
  push_north : int -> unit;
  walk : Timed_walk.leg list -> unit;
}

type walks = { to_octopus : Timed_walk.leg list; to_boat : Timed_walk.leg list }

let ( let* ) = Result.bind

let load_walks () =
  let* to_octopus = Timed_walk.load "to_octopus.tsv" in
  let* to_boat = Timed_walk.load "to_boat.tsv" in
  Ok { to_octopus; to_boat }

let play legs =
  ignore (Effects.submit (Timed_walk.commands legs) : Wire.batch_done)

let north ms =
  let push stick = play [ { Timed_walk.ms; stick; buttons = [] } ] in
  Result.iter push (Wire.stick 0. 1.)

let live_game_steps ~log =
  {
    field = Game_screen.live_game_steps ~log Place.read;
    push_north = north;
    walk = play;
  }

type timing = {
  sea_ms : int;
  push_ms : int;  (** one push north toward the island *)
  prompt_ms : int;  (** 登陸 showing after a push *)
  landing_ms : int;
  landed_ms : int;  (** from the boat showing to the walk's start *)
  lookout_ms : int;
  stand_ms : int;  (** from the octopus showing to the walk's start *)
  aboard_ms : int;
  save_ms : int;  (** the save after boarding *)
}

let timing =
  {
    sea_ms = 8000;
    push_ms = 350;
    prompt_ms = 1500;
    landing_ms = 20_000;
    landed_ms = 1400;
    lookout_ms = 25_000;
    stand_ms = 800;
    aboard_ms = 15_000;
    save_ms = 3000;
  }

let most_pushes = 5
let at_sea (p : Place.t) = p.at_sea
let shows steps ~timeout_ms holds = steps.field.await ~timeout_ms holds <> None

let rec sail_to_prompt steps ~pushes =
  let can_land (p : Place.t) = p.can_land in
  if shows steps ~timeout_ms:timing.prompt_ms can_land then Ok ()
  else if pushes = 0 then Error "the ship found no place to land"
  else (
    steps.push_north timing.push_ms;
    sail_to_prompt steps ~pushes:(pushes - 1))

let to_octopus steps walks =
  let boat (p : Place.t) = p.boat in
  if not (shows steps ~timeout_ms:timing.sea_ms at_sea) then
    Error "the party is not on the ship"
  else
    let* () = sail_to_prompt steps ~pushes:most_pushes in
    steps.field.press Wire.A;
    if shows steps ~timeout_ms:timing.landing_ms boat then (
      steps.field.wait timing.landed_ms;
      steps.walk walks.to_octopus;
      Ok ())
    else Error "the party did not land in the cave"

(* The walk ends with A at the boat; one more A when the party still stands
   beside it. *)
let board steps =
  let sails () = shows steps ~timeout_ms:timing.aboard_ms at_sea in
  let beside_boat () =
    match Game_screen.now steps.field with Some p -> p.boat | None -> false
  in
  let press_again () =
    steps.field.press Wire.A;
    sails ()
  in
  sails () || (beside_boat () && press_again ())

let to_ship steps walks =
  let lookout (p : Place.t) = p.octopus_lookout in
  if shows steps ~timeout_ms:timing.lookout_ms lookout then (
    steps.field.wait timing.stand_ms;
    steps.walk walks.to_boat;
    if board steps then (
      steps.field.wait timing.save_ms;
      Ok ())
    else Error "the walk back did not end on the ship")
  else Error "the party is not back before the octopus after the battle"
