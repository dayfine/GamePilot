(* A plain Day Care egg hatched on the egg RNG's lap below the house, then
   back below the man. *)

module M = Menu_input
module R = Daycare_step_route
module Failure = Pokemon_engine.Failure

let name = "daycare_hatch_egg"
let max_steps_limit = 65535

let decode args =
  Wild_rng_plan.opt_int ~where:(name ^ ".")
    ~default:Egg_hatch_ride.default_max_steps ~low:1 ~high:max_steps_limit
    "max_steps" args

type game_steps = {
  read_party : unit -> string list;
  ride_to_hatch : max_steps:int -> (bool, string) result;
  back_to_man : unit -> (unit, string) result;
}

let eggs party = List.length (List.filter (( = ) Party_species.egg) party)
let ride_failed e = Error (Failure.cause "daycare_ride_failed" e)

let not_hatched after =
  Printf.sprintf "the party reads %s after the hatch, still %d egg%s"
    (String.concat ", " after) (eggs after)
    (if eggs after = 1 then "" else "s")

let checked ~before after =
  if eggs after < eggs before then Ok after
  else Error (Failure.cause "daycare_not_hatched" (not_hatched after))

let no_hatch max_steps =
  Failure.cause "daycare_no_hatch"
    (Printf.sprintf "the egg did not hatch in %d steps" max_steps)

(* After the ride: back below the man, then the party read again. *)
let after_ride steps ~before ~max_steps = function
  | Error e -> ride_failed e
  | Ok false -> Error (no_hatch max_steps)
  | Ok true ->
      Result.bind
        (Result.map_error
           (Failure.cause "daycare_ride_failed")
           (steps.back_to_man ()))
        (fun () -> checked ~before (steps.read_party ()))

let hatch steps ~max_steps =
  let before = steps.read_party () in
  if eggs before = 0 then
    Error (Failure.cause "daycare_no_egg" "no egg in the party to hatch")
  else after_ride steps ~before ~max_steps (steps.ride_to_hatch ~max_steps)

let no_bike =
  "SELECT showed a box, not the bike: register the Bicycle on SELECT"

let ride_to_hatch ~log ~max_steps =
  if (Daycare_route_presses.live_game_steps ~log).mount_bike () then
    Ok (Egg_hatch_ride.ride ~log ~max_steps ())
  else Error no_bike

let back_to_man ~log () =
  R.walk_route
    (Daycare_route_presses.live_game_steps ~log)
    Daycare_collect_egg.back_to_man
  |> Result.map ignore

let hatch_live ~log ~party max_steps () =
  let steps =
    {
      read_party = Daycare_take.read_party ~log;
      ride_to_hatch = ride_to_hatch ~log;
      back_to_man = back_to_man ~log;
    }
  in
  match hatch steps ~max_steps with
  | Ok after ->
      party := Party_roster.of_list after;
      log ("Day Care: the egg hatched; party now " ^ String.concat ", " after)
  | Error cause -> M.raise_error (Error cause)

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok max_steps -> M.run (hatch_live ~log ~party max_steps)

let handlers ~log ~party = [ (name, run ~log ~party) ]
