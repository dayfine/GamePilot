(* GamePilot's own: the Day Care egg hatched on a lap below the house. *)

module R = Daycare_step_route
module M = Menu_input

let wall direction tiles = { R.direction; tiles; to_wall = true }

(* Off row 14 at once: while the parents make another egg, the Day Care man
   steps down from (16, 13) to (16, 14) and stops a leg along row 14 short
   ({!R.lap}'s east 9 stopped 3 tiles short, so its laps drifted). South to
   row 17's wall (16, 17), then east along row 16 to its wall (29, 16). *)
let row_16_east = 12
let man_to_lap = [ wall South 2; wall East row_16_east ]

(* Row 16 back and forth, wall to wall: (9, 16) by the wall at x 8, (28, 16)
   by the wall at x 29. A long leg spends less of the lap on each leg's
   overshoot into its wall than a short one (the column 28 lap's 8 tiles). *)
let lap_width = 19
let lap = [ wall West lap_width; wall East lap_width ]
let leg_steps = List.fold_left (fun n (l : R.leg) -> n + l.tiles) 0
let default_max_steps = 7000

type course = { to_lap : R.leg list; lap : R.leg list }

let daycare = { to_lap = man_to_lap; lap }

(* FiveIsland_WaterLabyrinth's island (pokefirered's layout, PokemonSimulation's
   map): from below the gentleman (14, 12), south to row 13 (water at (14, 14)),
   east to its end (17, 13) (water at x 18), then row 13 west to (11, 13)
   (water at x 10) and back, wall to wall. Clear of Alize, who wanders x 8 to 10
   and y 6 to 8 and sees one tile. *)
let labyrinth_row_13 = 6

let water_labyrinth =
  {
    to_lap = [ wall South 1; wall East 3 ];
    lap = [ wall West labyrinth_row_13; wall East labyrinth_row_13 ];
  }

let water_labyrinth_max_steps = 3500

let legs ?(course = daycare) ~max_steps () =
  let lap_steps = leg_steps course.lap in
  let laps =
    (max_steps - leg_steps course.to_lap + lap_steps - 1) / lap_steps
  in
  course.to_lap @ List.concat (List.init (max 0 laps) (fun _ -> course.lap))

(* FireRed's hatch starts with "Huh?" in the overworld box; the scene's own
   blue box then asks the nickname question (egg_hatch.c), read in light ink on
   the overworld box's first line. *)
let huh = "Huh?"
let nickname = "Would you like to nickname the newly"

(* Live timings, in ms: the box's line printed, a box left up after a hold
   (only the frame at hand: the next leg's race stops on a box that comes
   later, so no wait is spent per leg), a sign's box cleared, and the hatch
   scene and nickname question mashed through (the fork's hatch_daycare_egg
   mashes B 15 s). *)
let text_ms = 1500
let box_check_ms = 0
let clear_ms = 1500
let mash_ms = 15000

type leg_end = Hatch | Rode

let says_huh glyphs m =
  match Frlg_text.Dialog_lines.pick glyphs 0 [ huh ] m with
  | Read _ -> true
  | No_match _ -> false

let asks_nickname glyphs m =
  match Frlg_text.Dialog_lines.pick glyphs 0 [ nickname ] m with
  | Read _ -> true
  | No_match _ -> false

(* The hatch's own boxes, or any white box (a sign's, or "Huh?" still
   printing). *)
let box_or_hatch glyphs m =
  Frlg_readers.Dialog.dialog_up m || asks_nickname glyphs m

let hatch_box glyphs =
  match
    Effects.await ~timeout_ms:text_ms (fun m ->
        says_huh glyphs m || asks_nickname glyphs m)
  with
  | Holds _ -> true
  | Timeout -> false

let submit commands = ignore (Effects.submit commands : Wire.batch_done)

(* A box left up after the hold: the hatch's, or a sign's, cleared. *)
let after_hold glyphs =
  match Effects.await ~timeout_ms:box_check_ms (box_or_hatch glyphs) with
  | Timeout -> Rode
  | Holds _ when hatch_box glyphs -> Hatch
  | Holds _ ->
      M.mash Wire.B clear_ms;
      Rode

(* The leg raced against a box: the hatch's "Huh?" or nickname question ends
   the ride; another (a sign bumped) is cleared and the leg held to its wall
   again. *)
let ride_leg glyphs leg =
  match
    Effects.race
      (Daycare_route_presses.ride_hold_back_to_back leg)
      ~stop:(box_or_hatch glyphs)
  with
  | Effects.Finished _ -> after_hold glyphs
  | Stopped _ when hatch_box glyphs -> Hatch
  | Stopped _ ->
      M.mash Wire.B clear_ms;
      submit (Daycare_route_presses.ride_hold_back_to_back leg);
      after_hold glyphs

let log_lap ~log ~on_steps ~lap_legs ~steps k =
  if k mod lap_legs = 1 then (
    log
      (Printf.sprintf "Egg hatch: lap %d, %d steps ridden." (k / lap_legs) steps);
    on_steps steps)

let log_hatch ~log steps =
  log (Printf.sprintf "Egg hatch: \"Huh?\" within %d steps ridden." steps)

let log_none ~log steps =
  log (Printf.sprintf "Egg hatch: no hatch in %d steps." steps)

let rec ride_from ~log ~on_steps ~lap_legs glyphs k steps = function
  | [] ->
      log_none ~log steps;
      false
  | (leg : R.leg) :: rest ->
      log_lap ~log ~on_steps ~lap_legs ~steps k;
      let steps = steps + leg.tiles in
      if ride_leg glyphs leg = Hatch then (
        log_hatch ~log steps;
        on_steps steps;
        true)
      else ride_from ~log ~on_steps ~lap_legs glyphs (k + 1) steps rest

let ride_legs ~log ~on_steps ~course glyphs legs =
  ride_from ~log ~on_steps ~lap_legs:(List.length course.lap) glyphs 0 0 legs

let ( let* ) = Result.bind
let ( let+ ) x f = Result.map f x

let hatch_probes glyphs =
  let* white = Frlg_text.Dialog_lines.probes glyphs [ huh ] in
  let* line = Frlg_text.Dialog_lines.line glyphs 0 nickname in
  let+ blue =
    Frlg_text.Line_reading.probes ~ink:Frlg_text.Line_reading.light_ink glyphs
      line [ nickname ]
  in
  white @ blue

let ride ~log ?(on_steps = ignore) ?(course = daycare) ~max_steps () =
  let glyphs = Text_data.glyphs () in
  match hatch_probes glyphs with
  | Error e ->
      log ("Egg hatch: " ^ e);
      false
  | Ok text_probes ->
      let hatched =
        Effects.with_probes (Frlg_readers.Dialog.probes @ text_probes)
          (fun () ->
            ride_legs ~log ~on_steps ~course glyphs (legs ~course ~max_steps ()))
      in
      if hatched then (
        M.mash Wire.B mash_ms;
        M.settle_back ~label:"egg hatch" ~log);
      hatched
