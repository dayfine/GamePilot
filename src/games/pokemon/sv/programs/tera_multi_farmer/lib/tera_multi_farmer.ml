module Scope = Multi_console.Scope
module Barrier = Multi_console.Barrier
module Ivar = Multi_console.Ivar

type battle_outcome = Won | Lost
type battle_action = Attack of int | Cheer | Terastallize of int

type battle_turn_state =
  | Ongoing of { tera_ready : bool }
  | Finished of battle_outcome

type host_game_steps = {
  open_den_and_read_code : unit -> (string, string) result;
  start_raid : unit -> (unit, string) result;
  read_battle_turn : unit -> (battle_turn_state, string) result;
  perform_battle_action : battle_action -> (unit, string) result;
  finish_post_battle :
    outcome:battle_outcome ->
    reset:bool ->
    catch:bool ->
    ball:string ->
    (unit, string) result;
}

type joiner_game_steps = {
  open_portal_and_join : code:string -> (unit, string) result;
  ready_up : unit -> (unit, string) result;
  read_battle_turn : unit -> (battle_turn_state, string) result;
  perform_battle_action : battle_action -> (unit, string) result;
  finish_post_battle :
    outcome:battle_outcome -> catch:bool -> ball:string -> (unit, string) result;
}

type joiner = {
  slot : string;
  config : Tera_config.t;
  steps : joiner_game_steps;
}

type round_summary = {
  round : int;
  link_code : string;
  host_outcome : battle_outcome;
  joiner_outcomes : (string * battle_outcome) list;
}

type summary = {
  rounds_completed : int;
  wins : int;
  losses : int;
  rounds : round_summary list;
}

type limits = {
  min_joiners : int;
  max_joiners : int;
  local_code_len : int;
  online_code_len : int;
  max_battle_turns : int;
  default_phase_timeout_s : float;
}

let limits =
  {
    min_joiners = 1;
    max_joiners = 3;
    local_code_len = 4;
    online_code_len = 6;
    max_battle_turns = 200;
    default_phase_timeout_s = 120.0;
  }

let ( let* ) = Result.bind

let check_scope scope =
  if Scope.is_cancelled scope then
    let reason =
      Option.value (Scope.cancel_reason scope) ~default:"cancelled"
    in
    Error (Printf.sprintf "cancelled: %s" reason)
  else Ok ()

let choose_action ~(config : Tera_config.t) ~turn ~tera_ready ~tera_used =
  match config.cheer_turn with
  | Some ct when ct = turn -> (Cheer, tera_used)
  | _ when tera_ready && not tera_used -> (Terastallize config.move_slot, true)
  | _ -> (Attack config.move_slot, tera_used)

let step_battle_turn ~config ~act ~turn ~tera_used = function
  | Finished outcome -> Ok (`Done outcome)
  | Ongoing { tera_ready } ->
      let action, tera_used =
        choose_action ~config ~turn ~tera_ready ~tera_used
      in
      let* () = act action in
      Ok (`Next tera_used)

let run_raid_battle ~scope ~config ~read_turn ~act =
  let rec loop ~turn ~tera_used =
    let* () = check_scope scope in
    if turn > limits.max_battle_turns then
      Error
        (Printf.sprintf "raid battle exceeded %d turns" limits.max_battle_turns)
    else
      let* state = read_turn () in
      let* step = step_battle_turn ~config ~act ~turn ~tera_used state in
      match step with
      | `Done outcome -> Ok outcome
      | `Next tera_used -> loop ~turn:(turn + 1) ~tera_used
  in
  loop ~turn:1 ~tera_used:false

type round_sync = {
  code_ivar : string Ivar.t;
  lobby_joined : Barrier.t;
  battle_started : Barrier.t;
  battle_ended : Barrier.t;
  round_done : Barrier.t;
  timeout_s : float;
  renew_lease : (slot:string -> unit) option;
}

let create_round_sync ?log ~round ~slots ~timeout_s ~renew_lease () =
  let code_name = Printf.sprintf "round_%d_link_code" round in
  let code_ivar = Ivar.create ?log ~name:code_name () in
  let* lobby_joined = Barrier.create ?log ~phase:"lobby_joined" ~slots () in
  let* battle_started = Barrier.create ?log ~phase:"battle_started" ~slots () in
  let* battle_ended = Barrier.create ?log ~phase:"battle_ended" ~slots () in
  let* round_done = Barrier.create ?log ~phase:"round_done" ~slots () in
  Ok
    {
      code_ivar;
      lobby_joined;
      battle_started;
      battle_ended;
      round_done;
      timeout_s;
      renew_lease;
    }

let arrive ~scope ~slot ~sync barrier =
  let renew_lease = Option.map (fun f () -> f ~slot) sync.renew_lease in
  Barrier.arrive ~scope ?renew_lease ~slot ~timeout_s:sync.timeout_s barrier
  |> Result.map_error Barrier.describe_error

let validate_link_code raw =
  let code = String.trim raw in
  let len = String.length code in
  if len = limits.local_code_len || len = limits.online_code_len then Ok code
  else
    Error
      (Printf.sprintf "invalid raid link code %S (expected %d or %d chars)" raw
         limits.local_code_len limits.online_code_len)

let run_host_round ~scope ~slot ~sync ~(config : Tera_config.t)
    ~(steps : host_game_steps) =
  let* () = check_scope scope in
  let* raw_code = steps.open_den_and_read_code () in
  let* code = validate_link_code raw_code in
  let* () = Ivar.fill ~summary:Fun.id sync.code_ivar code in
  let* () = arrive ~scope ~slot ~sync sync.lobby_joined in
  let* () = check_scope scope in
  let* () = steps.start_raid () in
  let* () = arrive ~scope ~slot ~sync sync.battle_started in
  let* outcome =
    run_raid_battle ~scope ~config ~read_turn:steps.read_battle_turn
      ~act:steps.perform_battle_action
  in
  let* () = arrive ~scope ~slot ~sync sync.battle_ended in
  let* () = check_scope scope in
  let catch = Tera_config.catch_for_role config Host in
  let* () =
    steps.finish_post_battle ~outcome ~reset:config.host_resets ~catch
      ~ball:config.ball
  in
  let* () = arrive ~scope ~slot ~sync sync.round_done in
  Ok outcome

let run_joiner_round ~scope ~slot ~sync ~(joiner : joiner) =
  let* () = check_scope scope in
  let* code =
    Ivar.await ~scope ~timeout_s:sync.timeout_s sync.code_ivar
    |> Result.map_error Scope.describe_wait_error
  in
  let* () = check_scope scope in
  let* () = joiner.steps.open_portal_and_join ~code in
  let* () = arrive ~scope ~slot ~sync sync.lobby_joined in
  let* () = check_scope scope in
  let* () = joiner.steps.ready_up () in
  let* () = arrive ~scope ~slot ~sync sync.battle_started in
  let* outcome =
    run_raid_battle ~scope ~config:joiner.config
      ~read_turn:joiner.steps.read_battle_turn
      ~act:joiner.steps.perform_battle_action
  in
  let* () = arrive ~scope ~slot ~sync sync.battle_ended in
  let* () = check_scope scope in
  let catch = Tera_config.catch_for_role joiner.config Joiner in
  let* () =
    joiner.steps.finish_post_battle ~outcome ~catch ~ball:joiner.config.ball
  in
  let* () = arrive ~scope ~slot ~sync sync.round_done in
  Ok outcome

let build_round_summary ~round ~host_slot ~joiners ~code_ivar outcomes =
  let* link_code =
    match Ivar.peek code_ivar with
    | Some code -> Ok code
    | None -> Error "host did not publish a link code"
  in
  let* host_outcome =
    match List.assoc_opt host_slot outcomes with
    | Some o -> Ok o
    | None -> Error (Printf.sprintf "missing outcome for host %S" host_slot)
  in
  let rec collect acc = function
    | [] -> Ok (List.rev acc)
    | (j : joiner) :: rest -> (
        match List.assoc_opt j.slot outcomes with
        | Some o -> collect ((j.slot, o) :: acc) rest
        | None -> Error (Printf.sprintf "missing outcome for joiner %S" j.slot))
  in
  let* joiner_outcomes = collect [] joiners in
  Ok { round; link_code; host_outcome; joiner_outcomes }

let run_round ?parent ?log ~round ~timeout_s ~renew_lease ~host_slot
    ~host_config ~host_steps ~joiners () =
  let slots = host_slot :: List.map (fun (j : joiner) -> j.slot) joiners in
  let* sync = create_round_sync ?log ~round ~slots ~timeout_s ~renew_lease () in
  let joiner_by_slot = List.map (fun (j : joiner) -> (j.slot, j)) joiners in
  let worker ~scope ~slot =
    if slot = host_slot then
      run_host_round ~scope ~slot ~sync ~config:host_config ~steps:host_steps
    else
      match List.assoc_opt slot joiner_by_slot with
      | Some joiner -> run_joiner_round ~scope ~slot ~sync ~joiner
      | None -> Error (Printf.sprintf "unknown slot %S" slot)
  in
  let results =
    Multi_console.run_parallel ?parent ?log ~policy:Fail_fast ~slots worker
  in
  let* outcomes = Multi_console.all_ok results in
  build_round_summary ~round ~host_slot ~joiners ~code_ivar:sync.code_ivar
    outcomes

let validate_joiners joiners =
  let n = List.length joiners in
  if n < limits.min_joiners || n > limits.max_joiners then
    Error
      (Printf.sprintf "tera_multi_farmer requires %d to %d joiners (got %d)"
         limits.min_joiners limits.max_joiners n)
  else Ok ()

let summarize rounds_rev =
  let rounds = List.rev rounds_rev in
  let wins, losses =
    List.fold_left
      (fun (w, l) (r : round_summary) ->
        match r.host_outcome with Won -> (w + 1, l) | Lost -> (w, l + 1))
      (0, 0) rounds
  in
  { rounds_completed = List.length rounds; wins; losses; rounds }

let parent_cancelled = function
  | None -> false
  | Some scope -> Scope.is_cancelled scope

let run ?parent ?log ?(phase_timeout_s = limits.default_phase_timeout_s)
    ?renew_lease ?(host_slot = "host") ~(host_config : Tera_config.t)
    ~host_steps ~joiners () =
  let* () = validate_joiners joiners in
  let rec loop round acc =
    let reached_limit = host_config.rounds > 0 && round > host_config.rounds in
    let stopped_infinite = host_config.rounds = 0 && parent_cancelled parent in
    if reached_limit || stopped_infinite then Ok (summarize acc)
    else
      let* rs =
        run_round ?parent ?log ~round ~timeout_s:phase_timeout_s ~renew_lease
          ~host_slot ~host_config ~host_steps ~joiners ()
      in
      loop (round + 1) (rs :: acc)
  in
  loop 1 []
