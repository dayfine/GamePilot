open Grid_maps
open Grid_geometry

type t = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
  fight_trainer : unit -> (unit, Pokemon_engine.Failure.cause) result;
  watch_trainers : bool;
  walked : Walked_trail.t;
  log : string -> unit;
}

type at = { place : Connected_maps.place; facing : Direction.t option }

let after_leg_watch_ms = 500
let after_wild_leg_watch_ms = 3500

(* Times a walk goes on before a sign the plan did not walk into. *)
let max_sign_rejoins = 2

exception Walk_failed of Pokemon_engine.Failure.cause

(* Why a leg stopped short: something on the way, like a sign, or a trainer's
   battle mid-leg that placed the player, as a crossing's stop. *)
type leg_stop =
  | Sign_ahead
  | Placed_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list

exception Leg_blocked of leg_stop

let fail code fmt =
  Printf.ksprintf
    (fun s -> raise (Walk_failed (Pokemon_engine.Failure.cause code s)))
    fmt

let map_name t (place : Connected_maps.place) =
  (Connected_maps.map t.world.maps place.map).name

(* A hold on a leg with wild battles goes on watching after its release, so a
   battle set off by its last steps is timed from the hold's start: the walk
   learns how far it got. A battle whose flash comes as the hold ends is
   otherwise taken for one at the leg's end, and the walk goes on short. *)
let mover ~running ~wild direction hold_ms =
  Route_legs.mover ~running direction hold_ms
  @
  if wild then [ Wire.Wait { wait_ms = Walk_interrupts.flash_watch_ms } ]
  else []

(* A trainer's battle mid-leg, once fought: the one tile walked in a trainer's
   sight places the player ({!Walked_trail.place_by_battle}). *)
let fight_placing t ~beaten leg () =
  let placed (place, trainers) =
    match Trainer_crossing.after_trainer ~log:t.log t.world place trainers with
    | Stopped_by_trainer { world; at; fought } ->
        let at =
          { place = at; facing = Some leg.Grid_planning.Leg.direction }
        in
        raise (Leg_blocked (Placed_by_trainer (world, at, fought)))
    | Walked -> ()
  in
  Result.map
    (fun () ->
      Option.iter placed
        (Walked_trail.place_by_battle ~log:t.log t.world ~beaten t.walked leg))
    (t.fight_trainer ())

let walker t ~beaten leg ~running ~wild : Grid_walker.Leg_walker.t =
  let interrupts =
    if t.watch_trainers then
      Walk_interrupts.for_leg_fighting ~flee:t.flee
        ~fight_trainer:(fight_placing t ~beaten leg)
        ~wild
    else Walk_interrupts.for_leg ~flee:t.flee ~wild
  in
  { mover = mover ~running ~wild; interrupts; log = t.log; tracer = None }

(* A warp's fade, preview and fade-in waited out ({!Warp_wait}). With no fade
   the leg is held once more: a hold sent as the screen comes back from a
   battle can only turn the player, short of the warp. Unlike the fork, which
   taps into the warp one step at a time up to twice, the whole leg is held
   again. *)
let wait_out_warp t ~hold_again fade
    (leg : Connected_maps.place Grid_planning.Leg.t) =
  let preview =
    Map_previews.on_warp ~from_map:(map_name t leg.start)
      ~to_map:(map_name t leg.finish)
  in
  let steps_out = Frlg_steps.walked_out_onto t.world leg.finish in
  let wait fade = Warp_wait.wait_out ~log:t.log fade ~preview ~steps_out in
  let result =
    match wait fade with
    | Error { code = "no_warp_fade"; _ } ->
        t.log "Route: no fade after the hold onto the warp; held again.";
        wait (hold_again ())
    | r -> r
  in
  Result.iter_error (fun c -> raise (Walk_failed c)) result

(* Holds a leg; raises [Leg_blocked] when something on the way, like a sign,
   interrupted hold after hold. *)
let hold t ~beaten (leg : Connected_maps.place Grid_planning.Leg.t)
    (spec : Grid_walker.Leg_spec.t) ~running ~wild ~turn_first ~seen =
  if turn_first then
    ignore (Effects.submit (Route_legs.turn_tap spec.direction));
  let walker = walker t ~beaten leg ~running ~wild in
  let spec = { spec with stop_if_blocked = true } in
  let hold_spec spec =
    let fade = Grid_walker.Watch_along.create Warp_wait.faded in
    let hold_watchers = if leg.warps then [ fade ] else [] in
    let result = Grid_walker.Leg_walker.walk_leg ~hold_watchers walker spec in
    if result.stopped then raise (Leg_blocked Sign_ahead);
    fade
  in
  (* Counted from the screen when a person may block a step on it. *)
  let before = Walked_tiles.before_hold t.world ~wild leg spec in
  let fade = hold_spec spec in
  if leg.warps then
    wait_out_warp t ~hold_again:(fun () -> hold_spec spec) fade leg;
  (* A trainer's text after a leg that ends in their sight is theirs to
     speak: Trainer_crossing's watch waits for it, where the message interrupt
     would press B through it. *)
  (if not seen then
     let watch_ms =
       if wild then after_wild_leg_watch_ms else after_leg_watch_ms
     in
     let late = Grid_walker.Leg_walker.clear_late_interrupts walker ~watch_ms in
     (* A battle seen late may have cut the leg short of its wall. *)
     if late > 0 && spec.to_wall then (
       t.log "Route: walking to the wall again after it.";
       ignore (hold_spec spec : Grid_walker.Watch_along.t);
       ignore (Grid_walker.Leg_walker.clear_late_interrupts walker ~watch_ms)));
  Result.iter_error
    (fun c -> raise (Walk_failed c))
    (Walked_tiles.walk_rest ~log:t.log spec ~before ~hold:(fun rest ->
         ignore (hold_spec rest : Grid_walker.Watch_along.t)))

let check_step_off t (leg : Connected_maps.place Grid_planning.Leg.t) =
  if
    Frlg_steps.on_water t.world leg.start
    && not (Frlg_steps.on_water t.world leg.finish)
  then
    Result.iter_error
      (fun c -> raise (Walk_failed c))
      (Surf_tiles.stepped_off ())

let walk_plain t ~beaten ?(seen = false) at
    (leg : Connected_maps.place Grid_planning.Leg.t) =
  (match Route_legs.move_of t.world t.gait ~facing:at.facing leg with
  | Error e -> fail "route_unsupported" "%s" e
  | Ok (Turn d) ->
      if at.facing <> Some d then
        ignore (Effects.submit (Route_legs.turn_tap d))
  | Ok (Hold { spec; running; warps = _; wild; turn_first }) ->
      t.log ("Route: " ^ Grid_walker.Leg_spec.to_string spec);
      hold t ~beaten leg spec ~running ~wild ~turn_first ~seen;
      Walked_trail.walked t.world t.walked leg;
      check_step_off t leg);
  { place = leg.finish; facing = Some leg.facing_after }

(* A walk leg's end, or where trainers, now beaten with those before, stopped
   the player and stand beside them on [world]'s walked-up tiles. *)
type walked =
  | Walked of at
  | Stopped_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list

let crossing_steps t ~beaten now : Trainer_crossing.game_steps =
  {
    walk_piece =
      (fun ~seen piece -> now := walk_plain t ~beaten ~seen !now piece);
    await_trainer = Trainer_crossing.await_on_screen;
    flee = t.flee;
    fight_trainer = t.fight_trainer;
    log = t.log;
  }

let held_steps t (at : at) =
  Held_crossing_steps.make
    {
      world = t.world;
      gait = t.gait;
      flee = t.flee;
      fight_trainer = t.fight_trainer;
      log = t.log;
    }
    ~facing:at.facing

(* A crossed leg on water, held whole ({!Held_crossing}); on land, in pieces
   ({!Trainer_crossing}). *)
let held_ended t (leg : Connected_maps.place Grid_planning.Leg.t) outcome =
  (match outcome with
  | Trainer_crossing.Walked ->
      Walked_trail.walked t.world t.walked leg;
      check_step_off t leg
  | Stopped_by_trainer _ -> ());
  (outcome, { place = leg.finish; facing = Some leg.facing_after })

let cross t ~beaten at (leg : Connected_maps.place Grid_planning.Leg.t) =
  if Frlg_steps.on_water t.world leg.start then
    Held_crossing.walk (held_steps t at) t.world ~beaten leg
    |> Result.map (held_ended t leg)
    |> Option.some
  else if Trainer_crossing.crosses t.world ~beaten leg then
    let now = ref at in
    let steps = crossing_steps t ~beaten now in
    Some
      (Result.map
         (fun outcome -> (outcome, !now))
         (Trainer_crossing.walk steps t.world ~beaten leg))
  else None

let walk_one t ~beaten at (leg : Connected_maps.place Grid_planning.Leg.t) =
  let crossing =
    if t.watch_trainers && Held_crossing.watched t.world ~beaten leg then
      cross t ~beaten at leg
    else None
  in
  match crossing with
  | None -> Walked (walk_plain t ~beaten at leg)
  | Some (Error cause) -> raise (Walk_failed cause)
  | Some (Ok (Walked, ended)) -> Walked ended
  | Some (Ok (Stopped_by_trainer { world; at; fought }, _)) ->
      let at = { place = at; facing = Some leg.direction } in
      Stopped_by_trainer (world, at, fought @ beaten)

let last_leg legs = List.nth legs (List.length legs - 1)

(* The legs from [place], facing [facing], to where [legs] end. *)
let replan t place facing (legs : Connected_maps.place Grid_planning.Leg.t list)
    =
  let goal = last_leg legs in
  Grid_planning.Leg_planner.plan (Frlg_steps.model t.world) ~start:place
    ~start_facing:(Some facing)
    ~at_goal:(fun p -> Connected_maps.compare_place p goal.finish = 0)
    ~goal_facing:(Some goal.facing_after)

let blocked_failure (leg : Connected_maps.place Grid_planning.Leg.t) why =
  fail "leg_blocked" "%s: a message at every hold; %s"
    (Direction.name leg.direction)
    why

(* After [leg] was blocked: the legs on from the one sign on the maps that
   explains it, as the fork's after_blocked(). *)
let rejoin t ~before (leg : Connected_maps.place Grid_planning.Leg.t) legs =
  let starts = Before_signs.possible_starts ~before leg in
  match Before_signs.stops t.world starts leg with
  | [ stop ] -> (
      t.log
        (Printf.sprintf "Route: a sign ahead speaks at every hold; on from %s."
           (Tile_pos.to_string stop.tile));
      match replan t stop leg.direction legs with
      | Some legs ->
          Walked_trail.knows t.walked stop;
          ({ place = stop; facing = Some leg.direction }, legs)
      | None -> blocked_failure leg "no walk on from the sign")
  | [] -> blocked_failure leg "no sign on the maps is ahead: off the route"
  | _ -> blocked_failure leg "more than one sign could be ahead"

(* The legs on from a trainer's stop, round where they may stand: walled for
   this walk only, the next plans from the world again. *)
let past_trainer t (at : at) facing legs =
  match replan t at.place facing legs with
  | Some legs -> legs
  | None ->
      fail "trainer_in_the_way"
        "no walk on from %s past where the trainer may stand"
        (Tile_pos.to_string at.place.tile)

(* [legs] walked from [at], past [beaten]: [Ok] where they end, or [Error]
   where a sign leaves the player, the walker, [beaten] and the legs on. *)
let rec walk_past_trainer t ~beaten world (at : at) facing legs =
  Walked_trail.knows t.walked at.place;
  let t = { t with world } in
  walk_on t ~beaten ~before:None at (past_trainer t at facing legs)

and walk_on t ~beaten ~before at legs =
  match legs with
  | [] -> Ok at
  | leg :: rest -> (
      match walk_one t ~beaten at leg with
      | Walked next -> walk_on t ~beaten ~before:(Some leg) next rest
      | Stopped_by_trainer (world, at, beaten) ->
          walk_past_trainer t ~beaten world at leg.direction legs
      | exception Leg_blocked stop -> stopped t ~beaten ~before leg legs stop)

and stopped t ~beaten ~before leg legs = function
  | Placed_by_trainer (world, at, fought) ->
      walk_past_trainer t ~beaten:(fought @ beaten) world at leg.direction legs
  | Sign_ahead -> Error (t, beaten, rejoin t ~before leg legs)

let rec walk_legs t ~beaten ~rejoins at legs =
  match walk_on t ~beaten ~before:None at legs with
  | Ok at -> at
  | Error _ when rejoins >= max_sign_rejoins ->
      fail "leg_blocked"
        "a message at every hold, after walking on before %d signs" rejoins
  | Error (t, beaten, (at, legs)) ->
      walk_legs t ~beaten ~rejoins:(rejoins + 1) at legs

let walk t at legs =
  Walked_trail.start_from t.walked at.place;
  Result.join
    (Walk_interrupts.watched (fun () ->
         match walk_legs t ~beaten:[] ~rejoins:0 at legs with
         | at -> Ok at
         | exception Walk_failed cause -> Error cause))
