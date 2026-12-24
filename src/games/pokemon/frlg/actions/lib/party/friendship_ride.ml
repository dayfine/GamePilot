(* The hatch's laps ridden for their steps: every 128 steps, pokefirered's
   UpdateHappinessStepCounter gives each member a chance of friendship. *)

module M = Menu_input
module R = Daycare_step_route
module Failure = Pokemon_engine.Failure

let name = "friendship_ride"
let max_steps = 65535
let ( let* ) = Result.bind

let decode args =
  let where = name ^ "." in
  let* steps = Json_field.int ~where "steps" args in
  if steps >= 1 && steps <= max_steps then Ok steps
  else Json_field.error "%ssteps is %d, not 1..%d" where steps max_steps

type laps_end = All_ridden | Not_started | Egg_hatched of int

type game_steps = {
  get_on_bike : unit -> (unit, string) result;
  ride_laps : steps:int -> laps_end;
  get_off_bike : unit -> (unit, string) result;
}

let steps_ridden ~steps =
  R.steps (List.map (fun l -> R.Ride l) (Egg_hatch_ride.legs ~max_steps:steps))

let egg_hatched within =
  Failure.cause ~repeats:true "friendship_egg_hatched"
    (Printf.sprintf
       "a party egg hatched within %d steps: hatch it before the ride" within)

let ride_failed = Failure.cause "friendship_ride_failed"
let bike = Result.map_error ride_failed

let ride game ~steps =
  let* () = bike (game.get_on_bike ()) in
  match game.ride_laps ~steps with
  | Egg_hatched within -> Error (egg_hatched within)
  | Not_started -> Error (ride_failed "no leg ridden: the log says why")
  | All_ridden ->
      let* () = bike (game.get_off_bike ()) in
      Ok (steps_ridden ~steps)

let press_select ~log () =
  R.walk_route (Daycare_route_presses.live_game_steps ~log) [ R.Mount_bike ]
  |> Result.map ignore

(* The last leg's hold ends bumping the wall: the bump runs out before SELECT,
   or the game may drop the press. *)
let last_bump_ms = 500

let get_off_bike ~log () =
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = last_bump_ms } ] : Wire.batch_done);
  press_select ~log ()

(* [on_steps] is called after the first leg, so 0 means none was ridden. *)
let ride_laps ~log ~steps =
  let within = ref 0 in
  let hatched =
    Egg_hatch_ride.ride ~log ~label:"Friendship ride"
      ~on_steps:(fun n -> within := n)
      ~max_steps:steps ()
  in
  if hatched then Egg_hatched !within
  else if !within = 0 then Not_started
  else All_ridden

let ride_live ~log steps () =
  let game =
    {
      get_on_bike = press_select ~log;
      ride_laps = ride_laps ~log;
      get_off_bike = get_off_bike ~log;
    }
  in
  match ride game ~steps with
  | Ok ridden ->
      log (Printf.sprintf "Friendship ride: done, %d steps ridden." ridden)
  | Error cause -> M.raise_error (Error cause)

let run ~log (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok steps -> M.run (ride_live ~log steps)

let handlers ~log = [ (name, run ~log) ]
