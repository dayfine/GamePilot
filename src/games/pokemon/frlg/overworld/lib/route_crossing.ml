open Grid_maps
open Grid_geometry

type leg = Connected_maps.place Grid_planning.Leg.t
type at = { place : Connected_maps.place; facing : Direction.t option }

type deferred_count =
  Walked_tiles.held
  * (late_battle:bool ->
    Walked_tiles.held ->
    (Walked_tiles.held option, Pokemon_engine.Failure.cause) result)

type walked =
  | Plain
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

let crossing_steps (config : Held_crossing_steps.config) ~walk_plain now :
    Trainer_crossing.game_steps =
  let fled = ref false in
  let flee () =
    fled := true;
    config.flee ()
  in
  let later = ref None in
  {
    walk_piece =
      (fun ~seen piece ->
        later := None;
        let count_later = if seen then Some later else None in
        now := walk_plain ~flee ?count_later !now piece;
        fled := false);
    count_piece = count_piece later ~fled;
    await_trainer = Trainer_crossing.await_on_screen;
    flee;
    answer_text =
      Trainer_crossing.answer_on_screen ~message_ms:config.delays.message_ms
        ~fight_trainer:config.fight_trainer;
    log = config.log;
  }

let outcome_walked ~beaten (leg : leg) (outcome, ended) =
  match outcome with
  | Trainer_crossing.Walked -> Walked ended
  | Stopped_by_trainer { world; at; fought } ->
      Stopped_by_trainer
        (world, { place = at; facing = Some leg.direction }, fought @ beaten)

let held_ended ~on_walked (leg : leg) outcome =
  let ended = { place = leg.finish; facing = Some leg.facing_after } in
  match outcome with
  | Trainer_crossing.Walked ->
      Result.map (fun () -> (outcome, ended)) (on_walked leg)
  | Stopped_by_trainer _ -> Ok (outcome, ended)

(* A crossed leg on water, held whole ({!Held_crossing}); on land, in pieces
   ({!Trainer_crossing}). *)
let cross (config : Held_crossing_steps.config) ~beaten ~walk_plain
    ~on_held_walked at (leg : leg) =
  if Frlg_steps.on_water config.world leg.start then
    let steps = Held_crossing_steps.make config ~facing:at.facing in
    Result.bind
      (Held_crossing.walk steps config.world ~beaten leg)
      (held_ended ~on_walked:on_held_walked leg)
    |> Result.map (outcome_walked ~beaten leg)
  else if Trainer_crossing.crosses config.world ~beaten leg then
    let now = ref at in
    let steps = crossing_steps config ~walk_plain now in
    Trainer_crossing.walk steps config.world ~beaten leg
    |> Result.map (fun outcome -> outcome_walked ~beaten leg (outcome, !now))
  else Ok Plain

let walk (config : Held_crossing_steps.config) ~beaten ~walk_plain
    ~on_held_walked at leg =
  if Held_crossing.watched config.world ~beaten leg then
    cross config ~beaten ~walk_plain ~on_held_walked at leg
  else Ok Plain
