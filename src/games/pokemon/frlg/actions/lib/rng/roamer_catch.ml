module CR = Pokemon_catch.Catch_runner

type found = Shiny_intro | Unread_intro | Plain_intro | No_battle

type game_steps = {
  read_lead : unit -> (Room_policy.member, Pokemon_engine.Failure.cause) result;
  ball_row : string -> (int option, Pokemon_engine.Failure.cause) result;
  find_roamer : unit -> found;
  catch : ball_row:int -> Pokemon_catch.Catch_state.policy -> CR.outcome;
  finish_catch : unit -> bool;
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
  | Foe_ended _ -> "the roamer ended the battle (Roar, a flight or a faint)"
  | Foe_fainted _ -> "the roamer fainted"
  | Got_away _ -> "we ran from the roamer"
  | Paused { reason; _ } -> "paused: " ^ reason
  | Failed { reason; _ } -> "failed: " ^ reason

let catch steps plan ~party ~row moves =
  match steps.catch ~ball_row:row (Roamer_catch_plan.policy plan moves) with
  | CR.Caught _ -> caught steps plan ~party
  | outcome ->
      fail "roamer_catch_lost" "%s: reload the save and try again"
        (lost outcome)

let run steps (plan : Roamer_catch_plan.t) ~party =
  if party >= Capture.party_size then
    fail ~repeats:true "party_full" "the caught roamer needs a party slot"
  else
    let* lead = steps.read_lead () in
    let* moves = catcher_moves plan lead in
    let* row = ball_row steps plan in
    let* () = found steps (steps.find_roamer ()) in
    catch steps plan ~party ~row moves
