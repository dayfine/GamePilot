(* The Day Care man's egg collected without the RNG: pret's
   FourIsland_EventScript_DaycareMan, DAYCARE_EGG_WAITING asks "You do want
   it, yes?" (YES takes it); DAYCARE_TWO_MONS says they are doing fine. The
   steps between talks are the hatch's laps below the house. *)

module J = Json_field
module M = Menu_input
module R = Daycare_step_route
module Failure = Pokemon_engine.Failure

let name = "daycare_collect_egg"
let party_size = 6
let default_max_steps = 6000
let max_steps_limit = 65535

let decode args =
  Wild_rng_plan.opt_int ~where:(name ^ ".") ~default:default_max_steps ~low:1
    ~high:max_steps_limit "max_steps" args

let wall direction tiles = { R.direction; tiles; to_wall = true }

(* Row 16 west to the wall at x 8 (the lap's width from its east end), north
   to row 13's wall at (9, 13), and row 14 east to the wall at (19, 14):
   every leg ends on a wall wherever on row 16 it starts. Then two taps west
   onto (16, 14), below the man, on foot (a tap on the bike may ride on), and
   a turn north: a turn only, no step. *)
let row_16_west = 19
let to_row_14 = 2
let row_14_east = 9
let past_man = 2

let back_to_man =
  [
    R.Ride (wall West row_16_west);
    Ride (wall North to_row_14);
    Ride (wall East row_14_east);
    Mount_bike;
    Walk { direction = West; tiles = past_man; to_wall = false };
    Walk { direction = North; tiles = 0; to_wall = false };
  ]

let laps_per_visit = 6
let rides legs = List.map (fun l -> R.Ride l) legs

let visit =
  (R.Mount_bike :: rides Egg_hatch_ride.man_to_lap)
  @ List.concat (List.init laps_per_visit (fun _ -> rides Egg_hatch_ride.lap))
  @ back_to_man

let visit_steps = R.steps visit

type game_steps = {
  read_party : unit -> string list;
  talk_to_man : unit -> unit;
  ride_visit : unit -> (int, string) result;
  log : string -> unit;
}

let changed ~before ~after =
  Printf.sprintf "the party reads %s after the Day Care man, not %s or %s"
    (String.concat ", " after)
    (String.concat ", " before)
    (String.concat ", " (before @ [ Party_species.egg ]))

let no_egg ~ridden ~max_steps =
  Printf.sprintf "no egg from the Day Care man in %d steps (max_steps %d)"
    ridden max_steps

(* A talk and a read; another visit while under [max_steps]. Each talk is the
   untimed pickup: with an egg his YES takes it; with none the presses end in
   B through his lines, so the party read tells which. *)
let rec talk steps ~before ~max_steps ridden =
  steps.talk_to_man ();
  let after = steps.read_party () in
  if after = before @ [ Party_species.egg ] then Ok after
  else if after <> before then
    Error (Failure.cause "daycare_party_changed" (changed ~before ~after))
  else if ridden >= max_steps then
    Error (Failure.cause "daycare_no_egg" (no_egg ~ridden ~max_steps))
  else
    match steps.ride_visit () with
    | Error e -> Error (Failure.cause "daycare_ride_failed" e)
    | Ok n ->
        let ridden = ridden + n in
        steps.log
          (Printf.sprintf "Day Care: no egg yet; %d steps ridden." ridden);
        talk steps ~before ~max_steps ridden

let collect steps ~max_steps =
  let before = steps.read_party () in
  if List.length before >= party_size then
    Error (Failure.cause "daycare_party_full" "no party room for the egg")
  else talk steps ~before ~max_steps 0

let ride_visit ~log () =
  R.walk_route (Daycare_route_presses.live_game_steps ~log) visit
  |> Result.map (fun _ -> visit_steps)

(* The man stands at (16, 13) unless an egg was already waiting when Four
   Island last loaded (pret's FourIsland_EventScript_TrySetDayCareManPos moves
   him to (16, 14) then); a plan that walks out of the house just after leaving
   the parents has him at (16, 13). A turn north first: the plan may leave the
   player facing another way, and north into the man is only a bump. *)
let talk_to_man ~log () =
  ignore
    (Effects.submit (Frlg_overworld.Route_legs.turn_tap North)
      : Wire.batch_done);
  Egg_presses.untimed_pickup ~log ()

let collect_live ~log ~party max_steps () =
  let steps =
    {
      read_party = Daycare_take.read_party ~log;
      talk_to_man = talk_to_man ~log;
      ride_visit = ride_visit ~log;
      log;
    }
  in
  match collect steps ~max_steps with
  | Ok after ->
      party := Party_roster.of_list after;
      log ("Day Care: the egg collected; party now " ^ String.concat ", " after)
  | Error cause -> M.raise_error (Error cause)

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok max_steps -> M.run (collect_live ~log ~party max_steps)

let handlers ~log ~party = [ (name, run ~log ~party) ]
