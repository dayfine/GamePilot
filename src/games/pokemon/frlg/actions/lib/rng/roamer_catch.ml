module CR = Pokemon_catch.Catch_runner

type found = Shiny_intro | Unread_intro | Plain_intro | No_battle

type game_steps = {
  read_lead : unit -> (Room_policy.member, Pokemon_engine.Failure.cause) result;
  ball_row : string -> (int option, Pokemon_engine.Failure.cause) result;
  find_roamer : from_fly_spot:bool -> found;
  catch :
    ball_row:int ->
    decide:(Pokemon_catch.Catch_state.t -> Pokemon_catch.Catch_state.command) ->
    Pokemon_catch.Catch_state.policy ->
    CR.outcome;
  foe_fled : unit -> bool;
  foe_fled_asleep : unit -> float option;
  status_move_out : unit -> bool;
  finish_catch : unit -> bool;
  finish_run : unit -> (unit, Pokemon_engine.Failure.cause) result;
  shiny_at : int -> bool;
  hand_over : string -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind

let fail ?(repeats = false) code fmt =
  Printf.ksprintf
    (fun d -> Error (Pokemon_engine.Failure.cause ~repeats code d))
    fmt

let catcher_moves (plan : Roamer_catch_plan.t) (m : Room_policy.member) =
  match m.moves with
  | _ when m.species <> plan.catcher ->
      fail ~repeats:true "catcher_wrong" "slot 1 is a %s, not a %s" m.species
        plan.catcher
  | None -> fail "catcher_unread" "the %s's moves did not read" plan.catcher
  | Some _ when Option.fold ~none:false ~some:(( > ) plan.catcher_level) m.level
    ->
      fail ~repeats:true "catcher_level" "the %s is below Lv %d" plan.catcher
        plan.catcher_level
  | Some known -> (
      match Roamer_catch_plan.moves plan known with
      | Ok moves -> Ok moves
      | Error why -> fail ~repeats:true "catcher_moves" "%s" why)

let ball_row steps (plan : Roamer_catch_plan.t) =
  let ball = plan.capture.ball in
  let* row = steps.ball_row ball in
  match row with
  | Some r -> Ok r
  | None -> fail ~repeats:true "no_ball" "no %s in the Poké Balls pocket" ball

let found steps = function
  | Shiny_intro -> Ok ()
  | Unread_intro ->
      steps.log "Roamer catch: the intro's shiny check did not read; catching.";
      Ok ()
  | Plain_intro ->
      fail ~repeats:true "roamer_not_shiny"
        "the roamer's intro reads not shiny: the save holds no shiny roamer"
  | No_battle -> fail "roamer_not_found" "no roamer battle on Route 7"

let caught steps (plan : Roamer_catch_plan.t) ~party =
  let species = Capture_plan.target_name plan.capture.target in
  if not (steps.finish_catch ()) then (
    let why = "the " ^ species ^ " is caught, but its dialogs did not end" in
    steps.hand_over why;
    fail ~repeats:true Pokemon_engine.needs_takeover_code "%s" why)
  else if steps.shiny_at (party + 1) then (
    steps.log ("Roamer catch: the shiny " ^ species ^ " is caught.");
    Ok ())
  else
    fail ~repeats:true "roamer_not_shiny" "the caught %s shows no star" species

let lost = function
  | CR.Caught _ -> "caught"
  | No_balls _ -> "out of balls"
  | Foe_ended _ ->
      "the roamer ended the battle (Roar, a faint, or a flight past \
       lost_battles or not read)"
  | Foe_fainted _ -> "the roamer fainted"
  | Paused { reason; _ } -> "paused: " ^ reason
  | Failed { reason; _ } -> "failed: " ^ reason
  | Got_away _ -> "we ran (not asleep, or its HP unread)"

(* The status move refused for no PP: the battle stops there rather than
   throw balls at an awake roamer (the FRLG bag's PP items need the party
   menu's move list, which no reader reads yet). *)
let stopping_at_status_out ~status_slot ~out (steps : CR.game_steps) =
  let execute cmd =
    match (steps.execute cmd, cmd) with
    | Ok CR.Move_refused, Pokemon_catch.Catch_state.Use_move m
      when m = status_slot ->
        out := true;
        Error "the status move has no PP left"
    | result, _ -> result
  in
  { steps with execute }

let fled_line = "Roamer: it fled; hunting again (no reload)"

(* A roamer that fled keeps its HP and status (pokefirered's roamer.c,
   UpdateRoamerHPStatus): the session goes on and the hunt finds it again, up
   to the plan's [lost_battles]. A Roar, or an end not read as a flight,
   reloads: the console needs a reset after a roamer's Roar. *)
let percent = 100.0

(* Ran from it asleep, HP read: the series runner's save after the event keeps
   both for the catch's tries. *)
let banked steps hp =
  let* () = steps.finish_run () in
  steps.log
    (Printf.sprintf "Roamer: banked: HP %.0f%%, asleep; ran." (hp *. percent));
  Ok ()

let lost_catch outcome =
  fail "roamer_catch_lost" "%s: reload the save and try again" (lost outcome)

let rec bank steps (plan : Roamer_catch_plan.t) ~fled moves =
  let policy = Roamer_catch_plan.policy plan moves in
  match
    steps.catch ~ball_row:0
      ~decide:(Roamer_catch_plan.decide plan policy)
      policy
  with
  | CR.Got_away
      {
        foe_status = Some Pokemon_catch.Catch_state.Asleep;
        foe_hp_ratio = Some hp;
        _;
      } ->
      banked steps hp
  | CR.Foe_ended _ when Option.is_some (steps.foe_fled_asleep ()) ->
      let hp = Option.value ~default:0.0 (steps.foe_fled_asleep ()) in
      steps.log
        (Printf.sprintf "Roamer: banked: HP %.0f%%, asleep; it fled."
           (hp *. percent));
      Ok ()
  | _ when steps.status_move_out () ->
      fail "status_move_out" "the %s has no PP left for %s: reload the save"
        plan.catcher plan.status_move
  | CR.Foe_ended _ when steps.foe_fled () && fled < plan.lost_battles ->
      steps.log
        (Printf.sprintf "%s (%d of %d)." fled_line (fled + 1) plan.lost_battles);
      let* () = found steps (steps.find_roamer ~from_fly_spot:false) in
      bank steps plan ~fled:(fled + 1) moves
  | outcome -> lost_catch outcome

(* Chipped: the roamer ran after the chip (or we ran, its HP already low); the
   save after the event keeps the HP it lost. *)
let chip steps (plan : Roamer_catch_plan.t) moves =
  let policy = Roamer_catch_plan.policy plan moves in
  match
    steps.catch ~ball_row:0
      ~decide:(Roamer_catch_plan.decide plan policy)
      policy
  with
  | CR.Foe_ended _ when steps.foe_fled () ->
      steps.log
        (Printf.sprintf "Roamer: chipped with %s; it fled." plan.chip_move);
      Ok ()
  | CR.Got_away _ ->
      let* () = steps.finish_run () in
      steps.log "Roamer: its HP already read low; ran.";
      Ok ()
  | outcome -> lost_catch outcome

let rec catch steps (plan : Roamer_catch_plan.t) ~party ~row ~fled moves =
  let policy = Roamer_catch_plan.policy plan moves in
  match
    steps.catch ~ball_row:row
      ~decide:(Roamer_catch_plan.decide plan policy)
      policy
  with
  | CR.Caught _ -> caught steps plan ~party
  | _ when steps.status_move_out () ->
      fail "status_move_out" "the %s has no PP left for %s: reload the save"
        plan.catcher plan.status_move
  | CR.Foe_ended _ when steps.foe_fled () && fled < plan.lost_battles ->
      steps.log
        (Printf.sprintf "%s (%d of %d)." fled_line (fled + 1) plan.lost_battles);
      let* () = found steps (steps.find_roamer ~from_fly_spot:false) in
      catch steps plan ~party ~row ~fled:(fled + 1) moves
  | outcome -> lost_catch outcome

let catching steps (plan : Roamer_catch_plan.t) ~party moves =
  let* row = ball_row steps plan in
  let* () = found steps (steps.find_roamer ~from_fly_spot:plan.from_fly_spot) in
  catch steps plan ~party ~row ~fled:0 moves

(* A bank throws no ball and keeps no catch: no ball row, no party slot. *)
let banking steps (plan : Roamer_catch_plan.t) moves =
  let* () = found steps (steps.find_roamer ~from_fly_spot:plan.from_fly_spot) in
  bank steps plan ~fled:0 moves

let chipping steps (plan : Roamer_catch_plan.t) moves =
  let* () = found steps (steps.find_roamer ~from_fly_spot:plan.from_fly_spot) in
  chip steps plan moves

let run steps (plan : Roamer_catch_plan.t) ~party =
  match plan.mode with
  | Chip ->
      let* lead = steps.read_lead () in
      let* moves = catcher_moves plan lead in
      chipping steps plan moves
  | Bank ->
      let* lead = steps.read_lead () in
      let* moves = catcher_moves plan lead in
      banking steps plan moves
  | Catch when party >= Capture.party_size ->
      fail ~repeats:true "party_full" "the caught roamer needs a party slot"
  | Catch ->
      let* lead = steps.read_lead () in
      let* moves = catcher_moves plan lead in
      catching steps plan ~party moves
