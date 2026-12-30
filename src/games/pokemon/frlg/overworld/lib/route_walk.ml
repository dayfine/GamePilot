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

type at = { place : Connected_maps.place; facing : Direction.t option }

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
  Result.iter_error
    (fun c -> raise (Walk_failed c))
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
      Result.iter_error
        (fun c -> raise (Walk_failed c))
        (Walked_tiles.walk_rest ~log:t.log ~may_be_blocked ~wild
           ~late_battle:!fled ~hold held)

let check_step_off t (leg : Connected_maps.place Grid_planning.Leg.t) =
  let on_w p = Frlg_steps.on_water t.world p in
  if on_w leg.start && not (on_w leg.finish) then
    let nudge ms =
      ignore (Effects.submit (Route_legs.mover ~running:false leg.direction ms))
    in
    Result.iter_error
      (fun c -> raise (Walk_failed c))
      (Surf_tiles.stepped_off ~nudge ())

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
      check_step_off t leg);
  { place = leg.finish; facing = Some leg.facing_after }

type walked =
  | Walked of at
  | Stopped_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list

(* The piece's hold counted, or its rest held again and left to count; [fled]:
   a wild battle was fled since the hold ended. *)
let count_piece later ~fled () =
  match !later with
  | None -> Ok Trainer_crossing.Whole
  | Some (held, count) ->
      let counted = count ~late_battle:!fled held in
      fled := false;
      Result.map
        (fun rest ->
          later := Option.map (fun held -> (held, count)) rest;
          if Option.is_none rest then Trainer_crossing.Whole else Held_again)
        counted

let crossing_steps t ~beaten now : Trainer_crossing.game_steps =
  let t, fled = noting_flee t in
  let later = ref None in
  {
    walk_piece =
      (fun ~seen piece ->
        later := None;
        let count_later = if seen then Some later else None in
        now := walk_plain t ~beaten ?count_later !now piece;
        fled := false);
    count_piece = count_piece later ~fled;
    await_trainer = Trainer_crossing.await_on_screen;
    flee = t.flee;
    answer_text =
      Trainer_crossing.answer_on_screen ~message_ms:t.delays.message_ms
        ~fight_trainer:t.fight_trainer;
    log = t.log;
  }

let held_steps t (at : at) =
  Held_crossing_steps.make
    {
      world = t.world;
      gait = t.gait;
      flee = t.flee;
      fight_trainer = t.fight_trainer;
      delays = t.delays;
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

let replan_to t place facing (goal : Connected_maps.place Grid_planning.Leg.t) =
  Grid_planning.Leg_planner.plan (Frlg_steps.model t.world) ~start:place
    ~start_facing:(Some facing)
    ~at_goal:(fun p -> Connected_maps.compare_place p goal.finish = 0)
    ~goal_facing:(Some goal.facing_after)

let replan t place facing legs =
  replan_to t place facing (List.nth legs (List.length legs - 1))

let blocked_failure (leg : Connected_maps.place Grid_planning.Leg.t) why =
  fail "leg_blocked" "%s: a message at every hold; %s"
    (Direction.name leg.direction)
    why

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

(* Rejoin the interrupted leg's end first so remaining authored legs stay intact. *)
let past_trainer t (at : at) facing legs =
  let planned =
    match legs with
    | leg :: rest -> (
        match replan_to t at.place facing leg with
        | Some to_end -> Some (to_end @ rest)
        | None -> replan t at.place facing legs)
    | [] -> Some []
  in
  match planned with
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
