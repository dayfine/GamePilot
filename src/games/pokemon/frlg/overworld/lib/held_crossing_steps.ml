module Failure = Pokemon_engine.Failure

type config = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Failure.cause) result;
  fight_trainer : unit -> (unit, Failure.cause) result;
  delays : Walk_interrupts.delays;
  log : string -> unit;
}

(* The first frame a trainer's text is read on, and their battle once fought. *)
type text_seen = {
  mutable read_at : float option;
  mutable fought : (unit, Failure.cause) result option;
}

(* A text: closed, then a battle that follows is its trainer's, fought; with
   none it was a message (a Repel's end), and the leg goes on. *)
let text d seen : Grid_walker.Leg_interrupt.t =
  let fight_trainer () =
    seen.fought <- Some (d.fight_trainer ());
    Ok ()
  in
  let message =
    Walk_interrupts.message ~delay_ms:d.delays.message_ms ~fight_trainer ()
  in
  {
    message with
    seen =
      (fun m ->
        let up = Frlg_readers.Dialog.dialog_up m in
        if up && Option.is_none seen.read_at then seen.read_at <- Some m.t_ms;
        up);
    clear =
      (fun () ->
        message.clear ();
        if Option.is_none seen.fought then seen.read_at <- None);
  }

(* A hold on the water: wild battles fled, a text cleared, the hold
   watched on after its release so a battle its last step set off is timed
   from its start (as Route_walk's). *)
let walker d seen : Grid_walker.Leg_walker.t =
  {
    mover =
      (fun dir ms ->
        Route_legs.mover ~running:false dir ms
        @ [ Wire.Wait { wait_ms = Walk_interrupts.flash_watch_ms } ]);
    interrupts =
      [
        Walk_interrupts.wild_flash ~delay_ms:d.delays.flash_ms ~flee:d.flee;
        Walk_interrupts.wild_battle ~flee:d.flee;
        text d seen;
      ];
    log = d.log;
    tracer = None;
  }

let fresh () = { read_at = None; fought = None }

(* The last hold's start and its time a tile, for a text read after it. *)
type hold_timing = { start : float; tile_ms : int }

let held_after seen ~start (spec : Grid_walker.Leg_spec.t)
    (result : Grid_walker.Leg_spec.result) : Held_crossing.held =
  match (seen.read_at, seen.fought) with
  | Some t, Some fought ->
      Trainer_text
        {
          elapsed_ms = Float.to_int (t -. start);
          tile_ms = spec.tile_ms;
          fought;
        }
  | _ when result.stopped -> Stopped_short { tiles = result.tiles }
  | _ -> Held_whole

let hold_spec d ~facing leg =
  match Route_legs.move_of d.world d.gait ~facing leg with
  | Ok (Hold { spec; turn_first; _ }) -> Ok (spec, turn_first)
  | Ok (Turn _ | Tap_steps _) -> Error "a turn or bike tap on the water"
  | Error e -> Error e

(* Holds [leg] whole, open and stopping at its first interrupt. *)
let hold_leg d facing last_hold (leg : Trainer_crossing.leg) =
  match hold_spec d ~facing:!facing leg with
  | Error e -> Error (Failure.cause "route_unsupported" e)
  | Ok (spec, turn_first) ->
      d.log ("Route: " ^ Grid_walker.Leg_spec.to_string spec ^ ", held whole.");
      if turn_first then
        ignore (Effects.submit (Route_legs.turn_tap spec.direction));
      facing := Some spec.direction;
      let seen = fresh () in
      let spec = { spec with stop_on_interrupt = true; to_wall = false } in
      let start = Effects.now () in
      last_hold := Some { start; tile_ms = spec.tile_ms };
      let result = Grid_walker.Leg_walker.walk_leg (walker d seen) spec in
      Ok (held_after seen ~start spec result)

let after_hold_watch_ms = 3500

(* The text's time from the hold's start, and the hold's time a tile; with no
   hold timed, as late as can be: the leg's end. *)
let text_timing last_hold seen =
  match (last_hold, seen.read_at) with
  | Some h, Some t -> (Float.to_int (t -. h.start), h.tile_ms)
  | _ -> (max_int, 0)

let trainer_after last_hold seen fought : Held_crossing.after =
  let elapsed_ms, tile_ms = text_timing last_hold seen in
  Trainer_after { elapsed_ms; tile_ms; fought }

let watch_after d last_hold () : Held_crossing.after =
  let seen = fresh () in
  ignore
    (Grid_walker.Leg_walker.clear_late_interrupts (walker d seen)
       ~watch_ms:after_hold_watch_ms
      : int);
  match seen.fought with
  | Some f -> trainer_after !last_hold seen f
  | None -> Quiet

let make d ~facing : Held_crossing.game_steps =
  let facing = ref facing and last_hold = ref None in
  {
    hold_leg = hold_leg d facing last_hold;
    watch_after = watch_after d last_hold;
    log = d.log;
  }
