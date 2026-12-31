open Grid_maps
open Grid_geometry

type t = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
  fight_trainer : unit -> (unit, Pokemon_engine.Failure.cause) result;
  watch_trainers : bool;
  walked : Walked_trail.t;
  delays : Walk_interrupts.delays;
  log : string -> unit;
}

type at = Route_crossing.at = {
  place : Connected_maps.place;
  facing : Direction.t option;
}

let after_leg_watch_ms = 500
let after_wild_leg_watch_ms = 3500
let max_sign_rejoins = 2

exception Walk_failed of Pokemon_engine.Failure.cause

type leg_stop =
  | Sign_ahead
  | Placed_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list

exception Leg_blocked of leg_stop

let fail code fmt =
  Printf.ksprintf
    (fun s -> raise (Walk_failed (Pokemon_engine.Failure.cause code s)))
    fmt

let or_fail = function Ok v -> v | Error cause -> raise (Walk_failed cause)

let map_name t (place : Connected_maps.place) =
  (Connected_maps.map t.world.maps place.map).name

(* A hold on a wild leg keeps watching after release for late-flashing battles. *)
let mover ~running ~wild direction hold_ms =
  Route_legs.mover ~running direction hold_ms
  @
  if wild then [ Wire.Wait { wait_ms = Walk_interrupts.flash_watch_ms } ]
  else []

(* A mid-leg trainer battle places the player ({!Walked_trail}). *)
let fight_placing t ~beaten ~text leg () =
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
        (Walked_trail.place_by_battle ~log:t.log t.world ~beaten
           ~before_leg:(Trainer_text_timing.before_any_step text)
           t.walked leg))
    (t.fight_trainer ())

let walker t ~beaten leg ~running ~wild : Grid_walker.Leg_walker.t =
  let delays = t.delays and flee = t.flee in
  let text = Trainer_text_timing.create () in
  let interrupts =
    if t.watch_trainers then
      Walk_interrupts.for_leg_fighting ~delays ~flee ~wild
        ~fight_trainer:(fight_placing t ~beaten ~text leg)
      |> List.map (Trainer_text_timing.watch text)
    else Walk_interrupts.for_leg ~delays ~flee ~wild
  in
  let mover direction hold_ms =
    Trainer_text_timing.holding text;
    mover ~running ~wild direction hold_ms
  in
  { mover; interrupts; log = t.log; tracer = None }

(* A warp's fade, preview and fade-in waited out ({!Warp_wait}), the leg held
   again ([hold_again]) when no fade comes. *)
let wait_out_warp t ~hold_again fade
    (leg : Connected_maps.place Grid_planning.Leg.t) =
  let preview =
    Map_previews.on_warp ~from_map:(map_name t leg.start)
      ~to_map:(map_name t leg.finish)
  in
  let steps_out = Frlg_steps.walked_out_onto t.world leg.finish in
  or_fail
    (Warp_wait.wait_out_or_hold_again ~log:t.log ~hold_again fade ~preview
       ~steps_out)

(* A battle seen only after the hold may have cut the leg short, by more
   tiles than the screen can count (Walked_tiles.most_tiles): a warp leg, or
   one to a wall, which stops the player on its last tile however far they
   got, is held again. An open leg goes on from the screen's count, and fails
   when that is unclear (Walked_tiles.verdict). *)
let hold_after_late t (leg : Connected_maps.place Grid_planning.Leg.t)
    (spec : Grid_walker.Leg_spec.t) ~again =
  if leg.warps then (
    t.log "Route: wild battle instead of warp; holding warp leg again.";
    again ())
  else if spec.to_wall then (
    t.log "Route: a battle after the leg; walking to the wall again.";
    again ())

(* [t], and whether it has fled a battle. *)
let noting_flee t =
  let fled = ref false in
  let flee () =
    fled := true;
    t.flee ()
  in
  ({ t with flee }, fled)

(* Watches for a battle once the hold is over; [fled] then says one came. *)
let watch_late t still walker ~fled ~wild leg spec ~again =
  let watch_ms = if wild then after_wild_leg_watch_ms else after_leg_watch_ms in
  fled := false;
  if Leg_end_still.clear_late still walker ~watch_ms > 0 then
    hold_after_late t leg spec ~again

(* Holds a leg; raises [Leg_blocked] when something on the way, like a sign,
   interrupted hold after hold. *)
let hold t ~beaten (leg : Connected_maps.place Grid_planning.Leg.t)
    (spec : Grid_walker.Leg_spec.t) ~running ~wild ~turn_first ~count_later =
  (* Counted from the screen (Walked_tiles.counts), a wild battle on the way
     too: its flash's timing can be a tile off. Shot before the turn, which can
     set a battle off itself: a shot in its flash lines up with nothing. *)
  let count =
    Walked_tiles.count_from (Walked_tiles.before_hold ~tiles:spec.tiles leg)
  in
  if turn_first then
    ignore (Effects.submit (Route_legs.turn_tap spec.direction));
  let t, fled = noting_flee t in
  let walker = walker t ~beaten leg ~running ~wild in
  let spec = { spec with stop_if_blocked = true } in
  let still = Leg_end_still.create () in
  let hold_spec ?measured spec =
    let fade = Grid_walker.Watch_along.create Warp_wait.faded in
    let hold_watchers =
      if leg.warps then [ fade ] else [ Leg_end_still.hold_watcher still ]
    in
    let result =
      Grid_walker.Leg_walker.walk_leg ~hold_watchers ?measured walker spec
    in
    if result.stopped then raise (Leg_blocked Sign_ahead);
    fade
  in
  let rec do_hold spec =
    let fade = hold_spec ~measured:(Walked_tiles.measured count spec) spec in
    if leg.warps then
      wait_out_warp t ~hold_again:(fun () -> hold_spec spec) fade leg;
    if Option.is_none count_later then
      watch_late t still walker ~fled ~wild leg spec ~again:(fun () ->
          do_hold spec)
  in
  do_hold spec;
  let held = Walked_tiles.held_from count spec in
  let may_be_blocked = Walked_tiles.may_be_blocked t.world leg in
  let hold rest = ignore (hold_spec rest : Grid_walker.Watch_along.t) in
  let count_hold =
    Walked_tiles.count_hold ~log:t.log ~may_be_blocked ~wild ~hold
  in
  match count_later with
  | Some later -> later := Some (held, count_hold)
  | None ->
      or_fail
        (Walked_tiles.walk_rest ~log:t.log ~may_be_blocked ~wild
           ~late_battle:!fled ~hold held)

let check_step_off t (leg : Connected_maps.place Grid_planning.Leg.t) =
  let on_w p = Frlg_steps.on_water t.world p in
  if on_w leg.start && not (on_w leg.finish) then
    let nudge ms =
      ignore (Effects.submit (Route_legs.mover ~running:false leg.direction ms))
    in
    Surf_tiles.stepped_off ~nudge ()
  else Ok ()

let walk_plain t ~beaten ?count_later at
    (leg : Connected_maps.place Grid_planning.Leg.t) =
  (match Route_legs.move_of t.world t.gait ~facing:at.facing leg with
  | Error e -> fail "route_unsupported" "%s" e
  | Ok (Turn d) ->
      if at.facing <> Some d && t.gait <> Route_legs.Bike then
        ignore (Effects.submit (Route_legs.turn_tap d))
  | Ok (Tap_steps { direction; tiles; hold_ms; release_ms; turn_first }) ->
      t.log
        (Printf.sprintf "Route (bike): %s %d" (Direction.name direction) tiles);
      Route_legs.tap_commands direction ~tiles ~hold_ms ~release_ms ~turn_first
      |> List.iter (fun c -> ignore (Effects.submit c));
      Walked_trail.walked t.world t.walked leg
  | Ok (Hold { spec; running; warps = _; wild; turn_first }) ->
      t.log ("Route: " ^ Grid_walker.Leg_spec.to_string spec);
      hold t ~beaten leg spec ~running ~wild ~turn_first ~count_later;
      Walked_trail.walked t.world t.walked leg;
      or_fail (check_step_off t leg));
  { place = leg.finish; facing = Some leg.facing_after }

let crossing_config t : Held_crossing_steps.config =
  {
    world = t.world;
    gait = t.gait;
    flee = t.flee;
    fight_trainer = t.fight_trainer;
    delays = t.delays;
    log = t.log;
  }

type step_outcome =
  | Stepped of at
  | Stopped_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list

let walk_one t ~beaten at (leg : Connected_maps.place Grid_planning.Leg.t) =
  let walk_piece ~flee ?count_later at piece =
    walk_plain { t with flee } ~beaten ?count_later at piece
  in
  let on_held_walked leg =
    Walked_trail.walked t.world t.walked leg;
    check_step_off t leg
  in
  let crossed =
    if not t.watch_trainers then Route_crossing.Plain
    else
      Route_crossing.walk (crossing_config t) ~beaten ~walk_plain:walk_piece
        ~on_held_walked at leg
      |> or_fail
  in
  match crossed with
  | Plain -> Stepped (walk_plain t ~beaten at leg)
  | Walked next -> Stepped next
  | Stopped_by_trainer (world, at, beaten) ->
      Stopped_by_trainer (world, at, beaten)

let rejoin t ~before (leg : Connected_maps.place Grid_planning.Leg.t) legs =
  let stop, legs =
    or_fail (Route_replan.rejoin ~log:t.log t.world ~before leg legs)
  in
  Walked_trail.knows t.walked stop;
  ({ place = stop; facing = Some leg.direction }, legs)

(* [legs] walked from [at], past [beaten]: [Ok] where they end, or [Error]
   where a sign leaves the player, the walker, [beaten] and the legs on. *)
let rec walk_past_trainer t ~beaten world (at : at) facing legs =
  Walked_trail.knows t.walked at.place;
  let t = { t with world } in
  let legs = or_fail (Route_replan.past_trainer world at.place ~facing legs) in
  walk_on t ~beaten ~before:None at legs

and walk_on t ~beaten ~before at legs =
  match legs with
  | [] -> Ok at
  | leg :: rest -> (
      match walk_one t ~beaten at leg with
      | Stepped next -> walk_on t ~beaten ~before:(Some leg) next rest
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
