module Failure = Engine_run.Failure

type game_steps = {
  open_menu : unit -> (unit, Failure.cause) result;
  press : Wire.button -> int -> unit;
  nudge : float -> int -> (unit, Failure.cause) result;
  wait_for_landing : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

type nudge = { heading : float; hold_ms : int }
type point = { x : int; y : int }
type place = { name : string; coordinates : point }

let ( let* ) = Result.bind
let nav_ms = 500
let map_open_ms = 2_500
let prompt_ms = 1_500
let recentre_ms = 500

let rec nudge_all steps = function
  | [] -> Ok ()
  | n :: rest ->
      let* () = steps.nudge n.heading n.hold_ms in
      nudge_all steps rest

let run steps nudges =
  let* () = steps.open_menu () in
  steps.press Wire.Down nav_ms;
  steps.press Wire.A map_open_ms;
  steps.press Wire.X recentre_ms;
  let* () = nudge_all steps nudges in
  steps.press Wire.A prompt_ms;
  steps.press Wire.A prompt_ms;
  steps.log "SwSh taxi: called a Flying Taxi from the Town Map.";
  steps.wait_for_landing ()

(* Measured: Turffield's cursor spot and the taxi point near Motostoke's
   stadium, read off the map opened in Turffield. Taken as Motostoke's cursor
   spot: that stadium point, where the player stands after the opening
   ceremony. Derived: Motostoke's west Pokémon Center, the hold that lands on
   it from Motostoke's spot (250 ms left then 90 ms right, 160 ms left in all)
   times the cursor's speed. *)
let known_places =
  [
    { name = "turffield"; coordinates = { x = 435; y = 540 } };
    { name = "motostoke"; coordinates = { x = 936; y = 846 } };
    {
      name = "motostoke_west_pokemon_center";
      coordinates = { x = 680; y = 846 };
    };
  ]

(* Measured holds on the map: right 300 ms, down 300 ms and up 150 ms each
   moved the cursor about 1.6 native pixels per ms. *)
let cursor_px_per_ms = 1.6
let half_turn = 180.
let degrees_per_radian = half_turn /. Float.pi
let full_turn = 360.

let nudges_between a b =
  let dx = float_of_int (b.x - a.x) and dy = float_of_int (b.y - a.y) in
  if dx = 0. && dy = 0. then []
  else
    let heading = Float.atan2 dx (-.dy) *. degrees_per_radian in
    let heading = if heading < 0. then heading +. full_turn else heading in
    let hold_ms =
      Float.to_int (Float.round (Float.hypot dx dy /. cursor_px_per_ms))
    in
    [ { heading; hold_ms } ]

let find name =
  match List.find_opt (fun p -> p.name = name) known_places with
  | Some p -> Ok p.coordinates
  | None ->
      Error
        (Printf.sprintf "no taxi place %s; known: %s" name
           (String.concat ", " (List.map (fun p -> p.name) known_places)))

let nudges ~from ~destination =
  let* a = find from in
  let* b = find destination in
  Ok (nudges_between a b)

let string_arg key obj =
  match Json_field.find key obj with
  | Some (`String s) -> Ok s
  | Some _ -> Error (key ^ " is not a string.")
  | None -> Error (key ^ " is missing.")

let nudges_of_args obj =
  let* from = string_arg "from" obj in
  let* destination = string_arg "to" obj in
  nudges ~from ~destination
