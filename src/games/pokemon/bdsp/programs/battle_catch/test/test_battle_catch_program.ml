(* The full catcher against a stand-in battle. Buttons move the screen or its
   cursor, and the program reads synthetic probe results from that screen. *)

type screen =
  | Battle of int
  | Fight of int
  | Party of int
  | Switch of int
  | Balls of int
  | Fade
  | Overworld

type battle = {
  mutable screen : screen;
  mutable move : int;
  mutable asleep : bool;
  mutable red_hp : bool;
  mutable wall_in : bool;
  mutable throws : int;
  mutable fade_started : float;
  mutable now : float;
  mutable actions : string list;
}

let act state action = state.actions <- action :: state.actions

let choose_move state slot =
  state.move <- slot;
  (match slot with
  | 1 ->
      state.asleep <- true;
      act state "Sleep Powder"
  | 2 when state.asleep ->
      state.red_hp <- true;
      act state "False Swipe"
  | _ -> failwith "unexpected move or False Swipe before Sleep Powder");
  state.screen <- Battle 0

let choose_ball state offset =
  if offset <> -1 || (not state.wall_in) || not state.red_hp then
    failwith "threw the wrong ball or threw before the wall and red HP";
  state.throws <- state.throws + 1;
  act state "Luxury Ball";
  if state.throws = 1 then state.screen <- Battle 0
  else (
    state.fade_started <- state.now;
    state.screen <- Fade)

let press state button =
  match (state.screen, button) with
  | Battle row, Wire.Up -> state.screen <- Battle ((row + 3) mod 4)
  | Battle row, Wire.Down -> state.screen <- Battle ((row + 1) mod 4)
  | Battle 0, Wire.A -> state.screen <- Fight state.move
  | Battle 1, Wire.A -> state.screen <- Party 1
  | Battle 3, Wire.A -> failwith "confirmed Run"
  | Battle _, Wire.X ->
      state.screen <- Balls (if state.throws = 0 then 0 else -1)
  | Fight slot, Wire.Down -> state.screen <- Fight (slot + 1)
  | Fight slot, Wire.A -> choose_move state slot
  | Party slot, Wire.Down -> state.screen <- Party (slot + 1)
  | Party slot, Wire.A -> state.screen <- Switch slot
  | Switch 3, Wire.A ->
      state.wall_in <- true;
      act state "switch to slot 3";
      state.screen <- Battle 0
  | Balls offset, Wire.Left -> state.screen <- Balls (offset - 1)
  | Balls offset, Wire.A -> choose_ball state offset
  | _ -> failwith ("unexpected " ^ Wire.string_of_button button)

let color (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let hp prefix filled =
  List.init 10 (fun index ->
      let rgb = if index < filled then (50., 210., 70.) else (35., 35., 38.) in
      (prefix ^ string_of_int index, color rgb (4., 4., 4.)))

let action_menu state row =
  let cursor =
    List.concat_map
      (fun index ->
        List.map
          (fun side ->
            let id = Printf.sprintf "bdsp_battle_cursor_%d_%s" index side in
            let fraction = if index = row then 0.16 else 0. in
            (id, Wire.Color_count { fraction; mean = None }))
          [ "l"; "r" ])
      [ 0; 1; 2; 3 ]
  in
  let sleep =
    if state.asleep then color (121., 174., 225.) (12., 12., 12.)
    else color (245., 245., 245.) (3., 3., 3.)
  in
  [
    ("bdsp_battle_menu_fight", color (217., 92., 91.) (20., 20., 20.));
    ("bdsp_battle_menu_run", color (76., 144., 180.) (20., 20., 20.));
    ("bdsp_foe_slp", sleep);
  ]
  @ hp "bdsp_foe_hp_" (if state.red_hp then 1 else 10)
  @ hp "bdsp_ply_hp_" 10 @ cursor

let probes state =
  match state.screen with
  | Battle row -> action_menu state row
  | Fade when state.now < state.fade_started +. 2000. ->
      [ ("start_game.black", color (5., 5., 5.) (1., 1., 1.)) ]
  | Fade | Overworld ->
      state.screen <- Overworld;
      [ ("start_game.black", color (200., 200., 200.) (10., 10., 10.)) ]
  | Fight _ | Party _ | Switch _ | Balls _ -> []

let await_frame state predicate timeout =
  let deadline = state.now +. float_of_int timeout in
  let rec poll () =
    let frame : Effects.measurements =
      {
        Wire.seq = int_of_float state.now;
        t_ms = state.now;
        probes = probes state;
      }
    in
    if predicate frame then Effects.Holds frame
    else if state.now >= deadline then Effects.Timeout
    else (
      state.now <- min deadline (state.now +. 50.);
      poll ())
  in
  poll ()

let submit state commands =
  let advance ms = state.now <- state.now +. float_of_int ms in
  List.iter
    (function
      | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
          List.iter (press state) buttons;
          advance (hold_ms + cooldown_ms)
      | Wire.Wait { wait_ms } -> advance wait_ms)
    commands;
  { Wire.batch_id = "battle"; seq = int_of_float state.now; t_ms = state.now }

let play state run =
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            Effect.Deep.continue k
              (List.map (fun (s : Wire.probe_spec) -> s.id) specs))
    | Effects.Unsubscribe ids -> Some (fun k -> Effect.Deep.continue k ids)
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k state.now)
    | Effects.Submit cmds ->
        Some (fun k -> Effect.Deep.continue k (submit state cmds))
    | Effects.Await (predicate, timeout) ->
        Some
          (fun k ->
            Effect.Deep.continue k (await_frame state predicate timeout))
    | Effects.Show_log _ -> Some (fun k -> Effect.Deep.continue k ())
    | _ -> None
  in
  Effect.Deep.try_with run () { effc }

let int_option key : Run_options.declared =
  { key; value = Int_range (0, 6); presence = Required; doc = key }

let opening row =
  {
    screen = Battle row;
    move = 1;
    asleep = false;
    red_hp = false;
    wall_in = false;
    throws = 0;
    fade_started = 0.;
    now = 0.;
    actions = [];
  }

let options =
  let pairs = [ ("sleep_move", "1"); ("wall_slot", "3") ] in
  Result.get_ok
    (Run_options.check (List.map (fun (k, _) -> int_option k) pairs) pairs)

let run state =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  play state (Bdsp_battle_catch.Battle_catch.run ~picture ~options)

let () =
  let state = opening 1 in
  let caught, result = run state in
  if not caught then failwith result;
  if
    List.rev state.actions
    <> [
         "Sleep Powder";
         "False Swipe";
         "switch to slot 3";
         "Luxury Ball";
         "Luxury Ball";
       ]
  then failwith "the catcher did not play the expected battle";
  if state.screen <> Overworld then
    failwith "the catcher did not wait for the fade to clear"

let () =
  let state = opening (-1) in
  let caught, result = run state in
  if
    caught
    || result
       <> "bdsp.battle_catch: failed on groudon (timed out waiting for the \
           BDSP battle menu cursor; turns=0)"
  then failwith result;
  if state.actions <> [] || state.screen <> Battle (-1) then
    failwith "the catcher sent input before reading the highlighted command"
