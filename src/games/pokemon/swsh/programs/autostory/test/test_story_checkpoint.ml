module Plan = Swsh_engine.Plan
module Walk = Swsh_actions.Screen_walk
module Story = Swsh_autostory.Story_checkpoint

type call = Confirm | Input of Wire.command | Save

let route = Swsh_engine.Pose.{ place = "route"; spot = None }
let entrance = Swsh_engine.Pose.{ place = "station"; spot = Some "entrance" }

let plan =
  match Swsh_engine.Plan_decode.load "station.plan.json" with
  | Ok plan -> plan
  | Error reason -> failwith reason

let expected_hold ~degrees duration_ms =
  match Switch.Stick_tilt.tilt ~degrees ~duration_ms ~release_ms:0 () with
  | Ok input -> Input input
  | Error reason -> failwith reason

let stalled_frames ~start_ms count =
  let flow : Wire.Motion_flow.t =
    {
      dx = 0.0;
      dy = 0.0;
      speed = 0.0;
      div = 0.0;
      response = 0.92;
      coherence = 0.95;
      dt_ms = 60.0;
      cells = None;
    }
  in
  List.init count (fun i ->
      let at_ms = start_ms +. (Float.of_int i *. 50.0) in
      Walk.{ at_ms; flow = Some flow; area = None })

let rec feed_frames stop = function
  | [] -> Walk.Finished
  | frame :: rest ->
      if stop frame then Walk.Stopped frame else feed_frames stop rest

let run ?(start = route) ?(finish = entrance) ?(free = true)
    ?(confirm_results = []) ?(race_batches = []) reads =
  let calls = ref []
  and remaining = ref reads
  and position = ref start
  and confirms = ref confirm_results
  and batches = ref race_batches in
  let at_ms = ref 0. in
  let record call = calls := call :: !calls in
  let read_screen () =
    match !remaining with
    | observation :: rest ->
        remaining := rest;
        at_ms := !at_ms +. 25.;
        Walk.{ at_ms = !at_ms; observation }
    | [] -> failwith "unexpected screen read"
  in
  let next_confirm () =
    match !confirms with
    | ok :: rest ->
        confirms := rest;
        ok
    | [] -> free
  in
  let walk =
    Walk.
      {
        submit = (fun cmd -> record (Input cmd));
        race =
          (fun cmd ~stop ~until_screen:_ ->
            record (Input cmd);
            match !batches with
            | [] -> Finished
            | frames :: rest ->
                batches := rest;
                feed_frames stop frames);
        confirm_control =
          (fun () ->
            record Confirm;
            if next_confirm () then Ok ()
            else
              Error
                (Engine_run.Failure.cause "walk_not_free"
                   "control not confirmed"));
        read_screen;
        watch_area_banner = (fun walk -> walk ());
        log = ignore;
      }
  in
  let run_builtin = function
    | { Plan.kind = Save; _ } ->
        position := finish;
        Ok (record Save)
    | _ -> failwith "unexpected story action"
  in
  let unsupported action =
    Error (Engine_run.Failure.cause ~repeats:true "unsupported" action)
  in
  let steps =
    Story.
      {
        walk;
        mash_until_overworld =
          (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ -> unsupported "mash");
        open_menu = (fun () -> unsupported "open_menu");
        align_camera = (fun _ -> unsupported "align_camera");
        herd_wooloo = (fun _ -> unsupported "herd_wooloo");
        game_actions = [];
        run_builtin;
        save = (fun () -> unsupported "save");
        load_map = (fun _ -> Error "no maps");
        read_position = (fun () -> Some !position);
        log = ignore;
      }
  in
  let result =
    Story.run steps plan |> Result.map_error Story.failure_to_string
  in
  assert (!remaining = []);
  (result, List.rev !calls)

let check_error expected (result, calls) expected_calls =
  (match result with
  | Ok () -> failwith "checkpoint unexpectedly passed"
  | Error reason ->
      if not (String.starts_with ~prefix:expected reason) then failwith reason);
  assert (calls = expected_calls)

let check_walk_args fields expected =
  match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode -> (
      match decode ~where:"args." fields with
      | Ok _ -> failwith "walk args unexpectedly accepted"
      | Error reason ->
          if not (String.starts_with ~prefix:expected reason) then
            failwith reason)

(* [fake_menu_steps] stands in for SwSh's X menu / Bag UI probes and controller
   sink: it tracks whether the X menu or Bag is open, advances a simulated clock
   on each Wait/Press command, and records every button pressed. *)
let fake_menu_steps ?(open_succeeds = true) ?(bag_b_presses = Some 2)
    ?(y_comm_icon = false) () =
  let now_ms = ref 0 in
  let menu_open = ref false in
  let in_bag = ref false in
  let bag_b_seen = ref 0 in
  let presses = ref [] in
  let handle_button = function
    | Wire.X when open_succeeds -> menu_open := true
    | Wire.A when !menu_open ->
        menu_open := false;
        in_bag := true
    | Wire.B when !in_bag -> (
        incr bag_b_seen;
        match bag_b_presses with
        | Some n when !bag_b_seen >= n ->
            in_bag := false;
            menu_open := true
        | _ -> ())
    | Wire.B when !menu_open -> menu_open := false
    | _ -> ()
  in
  let apply_cmd = function
    | Wire.Wait { wait_ms } -> now_ms := !now_ms + wait_ms
    | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
        List.iter
          (fun b ->
            presses := b :: !presses;
            handle_button b)
          buttons;
        now_ms := !now_ms + hold_ms + cooldown_ms
  in
  let steps : Swsh_autostory.Menu_control.game_steps =
    {
      read_screen =
        (fun () ->
          {
            main_menu = !menu_open;
            save_screen = Swsh_readers.Save_screen.Not_shown;
            y_comm_icon = y_comm_icon && not !menu_open;
          });
      submit = List.iter apply_cmd;
      now = (fun () -> float_of_int !now_ms);
      log = ignore;
    }
  in
  (steps, presses)

let expected_potion_buttons =
  Wire.[ X; Right; Right; A; A; A; A; A; B; B; Left; Left; B ]

let test_use_potion () =
  let module Menu = Swsh_autostory.Menu_control in
  let steps, presses = fake_menu_steps () in
  assert (Menu.use_potion steps = Ok ());
  assert (List.rev !presses = expected_potion_buttons);
  (let steps, _ = fake_menu_steps ~open_succeeds:false () in
   match Menu.use_potion steps with
   | Error { code = "menu_not_open"; _ } -> ()
   | _ -> failwith "expected menu_not_open");
  (let steps, _ = fake_menu_steps ~bag_b_presses:None () in
   match Menu.use_potion steps with
   | Error { code = "bag_not_closed"; _ } -> ()
   | _ -> failwith "expected bag_not_closed");
  (* Story_checkpoint dispatches the "use_potion" game_action to Menu_control. *)
  let menu_steps, dispatched = fake_menu_steps () in
  let potion_event : Plan.event =
    {
      id = "heal";
      kind = Plan.Named_action [];
      way = Some "use_potion";
      why = "heal lead";
      skip_if = [];
      declared_after = None;
      once_per_save = false;
      time_limit_s = None;
    }
  in
  let potion_plan =
    {
      plan with
      checkpoint =
        { plan.checkpoint with start = None; events = [ potion_event ] };
      postconditions = None;
    }
  in
  let unsupported action =
    Error (Engine_run.Failure.cause ~repeats:true "unsupported" action)
  in
  let story_steps : Story.game_steps =
    {
      walk =
        {
          submit = ignore;
          race = (fun _ ~stop:_ ~until_screen:_ -> Finished);
          confirm_control = (fun () -> Ok ());
          read_screen = (fun () -> { at_ms = 0.; observation = Overworld });
          watch_area_banner = (fun walk -> walk ());
          log = ignore;
        };
      mash_until_overworld =
        (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ -> unsupported "mash");
      open_menu = (fun () -> unsupported "open_menu");
      align_camera = (fun _ -> unsupported "align_camera");
      herd_wooloo = (fun _ -> unsupported "herd_wooloo");
      game_actions = [ ("use_potion", fun _ _ -> Menu.use_potion menu_steps) ];
      load_map = (fun _ -> Error "no maps");
      read_position = (fun () -> None);
      run_builtin = (fun _ -> unsupported "builtin");
      save = (fun () -> unsupported "save");
      log = ignore;
    }
  in
  assert (Story.run story_steps potion_plan = Ok ());
  assert (List.rev !dispatched = expected_potion_buttons)

(* A walk into a wild battle (its endpoint the battle's white fade) clears a
   dialog it did not ask for, such as "You found a note!", and walks on. *)
let test_walk_clearing_battles_dialog_on_the_way () =
  let leg ms = { Engine_rules.Stick_leg.angle_deg = 270.; walk_ms = ms } in
  let battle_walk : Swsh_rules.walk =
    {
      legs = [ leg 1200 ];
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
      endpoint = Some Fade_white;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      style = Free_camera;
    }
  in
  let walk_event : Plan.event =
    {
      id = "walk_into_onix";
      kind = Plan.Game (Walk_clearing_battles battle_walk);
      way = None;
      why = "Walk into the Onix.";
      skip_if = [];
      declared_after = None;
      once_per_save = false;
      time_limit_s = None;
    }
  in
  let walk_plan : Swsh_engine.Plan.t =
    {
      plan with
      checkpoint =
        { plan.checkpoint with start = None; events = [ walk_event ] };
      postconditions = None;
    }
  in
  let mashed = ref 0 in
  (* The note prompt stays up through the walk's first read and its five
     re-reads of an unexpected endpoint. *)
  let screen_q = ref (List.init 6 (fun _ -> Walk.Endpoint Dialog)) in
  let next_screen () =
    match !screen_q with
    | x :: rest ->
        screen_q := rest;
        { Walk.at_ms = 0.; observation = x }
    | [] -> { Walk.at_ms = 0.; observation = Walk.Endpoint Fade_white }
  in
  let story_steps : Story.game_steps =
    {
      walk =
        {
          submit = ignore;
          race = (fun _ ~stop:_ ~until_screen:_ -> Walk.Finished);
          confirm_control = (fun () -> Ok ());
          read_screen = next_screen;
          watch_area_banner = (fun walk -> walk ());
          log = ignore;
        };
      mash_until_overworld =
        (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ ->
          incr mashed;
          Ok ());
      open_menu = (fun () -> Ok ());
      align_camera = (fun _ -> Ok ());
      herd_wooloo = (fun _ -> Ok ());
      game_actions = [];
      load_map = (fun _ -> Error "no maps");
      read_position = (fun () -> None);
      run_builtin = (fun _ -> Ok ());
      save = (fun () -> Ok ());
      log = ignore;
    }
  in
  (match Story.run story_steps walk_plan with
  | Ok () -> ()
  | Error f -> failwith (Story.failure_to_string f));
  assert (!mashed = 1)

(* A wild battle's fade before the last leg of a walk that ends on a black
   fade is cleared like a battle, and the walk goes on to its own fade. *)
let test_walk_clearing_battles_early_fade () =
  let leg = { Engine_rules.Stick_leg.angle_deg = 0.; walk_ms = 500 } in
  let gate_walk : Swsh_rules.walk =
    {
      legs = [ leg; leg ];
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
      endpoint = Some Fade_black;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      style = Free_camera;
    }
  in
  let walk_event : Plan.event =
    {
      id = "to_gate";
      kind = Plan.Game (Walk_clearing_battles gate_walk);
      way = None;
      why = "Ride to the gate.";
      skip_if = [];
      declared_after = None;
      once_per_save = false;
      time_limit_s = None;
    }
  in
  let walk_plan : Swsh_engine.Plan.t =
    {
      plan with
      checkpoint =
        { plan.checkpoint with start = None; events = [ walk_event ] };
      postconditions = None;
    }
  in
  let mashed = ref 0 in
  let read_screen () =
    { Walk.at_ms = 0.; observation = Walk.Endpoint Fade_black }
  in
  let story_steps : Story.game_steps =
    {
      walk =
        {
          submit = ignore;
          race = (fun _ ~stop:_ ~until_screen:_ -> Walk.Finished);
          confirm_control = (fun () -> Ok ());
          read_screen;
          watch_area_banner = (fun walk -> walk ());
          log = ignore;
        };
      mash_until_overworld =
        (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ ->
          incr mashed;
          Ok ());
      open_menu = (fun () -> Ok ());
      align_camera = (fun _ -> Ok ());
      herd_wooloo = (fun _ -> Ok ());
      game_actions = [];
      load_map = (fun _ -> Error "no maps");
      read_position = (fun () -> None);
      run_builtin = (fun _ -> Ok ());
      save = (fun () -> Ok ());
      log = ignore;
    }
  in
  (match Story.run story_steps walk_plan with
  | Ok () -> ()
  | Error f -> failwith (Story.failure_to_string f));
  assert (!mashed = 1)

let test_walk_clearing_battles_endpoint_during_stall () =
  let dialog_walk : Swsh_rules.walk =
    {
      legs = [ { Engine_rules.Stick_leg.angle_deg = 338.; walk_ms = 600 } ];
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
      endpoint = Some Dialog;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      style = Steer;
    }
  in
  let walk_event : Plan.event =
    {
      id = "walk_to_fog_hop";
      kind = Plan.Game (Walk_clearing_battles dialog_walk);
      way = None;
      why = "Walk into Hop's fog dialog.";
      skip_if = [];
      declared_after = None;
      once_per_save = false;
      time_limit_s = None;
    }
  in
  let walk_plan : Swsh_engine.Plan.t =
    {
      plan with
      checkpoint =
        { plan.checkpoint with start = None; events = [ walk_event ] };
      postconditions = None;
    }
  in
  let run_case ~post_confirm_obs ~after_mash_obs =
    let mashed = ref 0 in
    let confirm_q = ref [ true; false; true ] in
    let screen_q =
      (* The walk's endpoint grace polls read six frames before recovery. *)
      ref
        ((Walk.Overworld :: List.init 6 (fun _ -> Walk.Overworld))
        @ (post_confirm_obs :: after_mash_obs))
    in
    let race_q =
      (* The last leg is one held race: 11 stalled frames, 0 to 500 ms. *)
      ref [ stalled_frames ~start_ms:0.0 11; [] ]
    in
    let at_ms = ref 0. in
    let next_screen () =
      at_ms := !at_ms +. 25.;
      match !screen_q with
      | x :: rest ->
          screen_q := rest;
          { Walk.at_ms = !at_ms; observation = x }
      | [] -> { Walk.at_ms = !at_ms; observation = Walk.Overworld }
    in
    let next_confirm () =
      match !confirm_q with
      | true :: rest ->
          confirm_q := rest;
          Ok ()
      | false :: rest ->
          confirm_q := rest;
          Error (Engine_run.Failure.cause "walk_not_free" "menu did not open")
      | [] -> Ok ()
    in
    let race _cmd ~stop ~until_screen:_ =
      let batch =
        match !race_q with
        | b :: rest ->
            race_q := rest;
            b
        | [] -> []
      in
      match List.find_opt stop batch with
      | Some frame -> Walk.Stopped frame
      | None -> Walk.Finished
    in
    let story_steps : Story.game_steps =
      {
        walk =
          {
            submit = ignore;
            race;
            confirm_control = next_confirm;
            read_screen = next_screen;
            watch_area_banner = (fun walk -> walk ());
            log = ignore;
          };
        mash_until_overworld =
          (fun ~flee ~b_after_a:_ ~timeout_ms:_ ->
            assert flee;
            incr mashed;
            Ok ());
        open_menu = (fun () -> Ok ());
        align_camera = (fun _ -> Ok ());
        herd_wooloo = (fun _ -> Ok ());
        game_actions = [];
        load_map = (fun _ -> Error "no maps");
        read_position = (fun () -> None);
        run_builtin = (fun _ -> Ok ());
        save = (fun () -> Ok ());
        log = ignore;
      }
    in
    let result = Story.run story_steps walk_plan in
    (result, !mashed)
  in
  (* When Hop's dialog appears during a stall on Walk_clearing_battles,
     recover_stall stops the walk instead of mashing through the dialog. *)
  assert (
    run_case ~post_confirm_obs:(Walk.Endpoint Dialog) ~after_mash_obs:[]
    = (Ok (), 0));
  (* When a battle interrupts during a stall instead of the dialog endpoint,
     recover_stall clears the battle and resumes until Dialog appears. *)
  assert (
    run_case ~post_confirm_obs:Walk.Battle
      ~after_mash_obs:[ Walk.Endpoint Dialog; Walk.Endpoint Dialog ]
    = (Ok (), 1))

let wall_walk_plan ?(after = []) ~clear_battles walk =
  let action =
    if clear_battles then Swsh_rules.Action.Walk_clearing_battles walk
    else Swsh_rules.Action.Walk walk
  in
  let event : Plan.event =
    {
      id = "wall_walk";
      kind = Plan.Game action;
      way = None;
      why = "walk to wall";
      skip_if = [];
      declared_after = None;
      once_per_save = false;
      time_limit_s = None;
    }
  in
  {
    plan with
    checkpoint = { plan.checkpoint with start = None; events = event :: after };
    postconditions = None;
  }

let run_wall_walk ?confirm ?after ?(screens = []) ~clear_battles
    ~confirm_results ~race_batches walk =
  let calls = ref []
  and confirms = ref confirm_results
  and batches = ref race_batches
  and screen_queue = ref screens
  and logs = ref []
  and mashes = ref 0 in
  let record call = calls := call :: !calls in
  let next_confirm () =
    match !confirms with
    | ok :: rest ->
        confirms := rest;
        ok
    | [] -> true
  in
  let next_screen () =
    match !screen_queue with
    | obs :: rest ->
        screen_queue := rest;
        { Walk.at_ms = 0.; observation = obs }
    | [] -> { Walk.at_ms = 0.; observation = Overworld }
  in
  let unsupported action =
    Error (Engine_run.Failure.cause ~repeats:true "unsupported" action)
  in
  let steps : Story.game_steps =
    {
      walk =
        {
          submit = (fun cmd -> record (Input cmd));
          race =
            (fun cmd ~stop ~until_screen:_ ->
              record (Input cmd);
              match !batches with
              | [] -> Finished
              | frames :: rest ->
                  batches := rest;
                  feed_frames stop frames);
          confirm_control =
            Option.value confirm ~default:(fun () ->
                record Confirm;
                if next_confirm () then Ok ()
                else
                  Error
                    (Engine_run.Failure.cause "walk_not_free"
                       "control not confirmed"));
          read_screen = next_screen;
          watch_area_banner = (fun walk -> walk ());
          log = (fun line -> logs := line :: !logs);
        };
      mash_until_overworld =
        (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ ->
          incr mashes;
          Ok ());
      open_menu = (fun () -> unsupported "open_menu");
      align_camera = (fun _ -> unsupported "align_camera");
      herd_wooloo = (fun _ -> unsupported "herd_wooloo");
      game_actions = [];
      load_map = (fun _ -> Error "no maps");
      read_position = (fun () -> None);
      run_builtin = (fun _ -> unsupported "builtin");
      save = (fun () -> unsupported "save");
      log = (fun line -> logs := line :: !logs);
    }
  in
  let result = Story.run steps (wall_walk_plan ?after ~clear_battles walk) in
  (result, List.rev !calls, !mashes, List.rev !logs)

let test_wall_arrival () =
  let leg ms = `List [ `List [ `Int 90; `Int ms ] ] in
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode -> (
      match
        decode ~where:"args." [ ("legs", leg 8000); ("end", `String "wall") ]
      with
      | Ok (Swsh_rules.Action.Walk { endpoint = None; stop_on_wall = true; _ })
        ->
          ()
      | Ok _ -> failwith "expected endpoint=None, stop_on_wall=true"
      | Error reason -> failwith reason));
  let walk : Swsh_rules.walk =
    {
      legs = [ { angle_deg = 90.0; walk_ms = 8000 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = true;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let east_8000 = expected_hold ~degrees:90. 8000 in
  let stall_frames = stalled_frames ~start_ms:0.0 12 in
  (* Stall + confirm_control Ok -> wall reached cleanly, no sidestep. *)
  let result, calls, mashes, logs =
    run_wall_walk ~clear_battles:false ~confirm_results:[ true; true ]
      ~race_batches:[ stall_frames ] walk
  in
  assert (result = Ok ());
  assert (calls = [ Confirm; east_8000; Confirm ]);
  assert (mashes = 0);
  assert (List.mem "SwSh walk: wall reached." logs);
  (* Stall + confirm_control Error on clear_battles -> clears battle, resumes
     walking remaining duration (only the 100 ms grace frames before stall are
     deducted, not the 300 ms stall window), then stops cleanly when wall is
     reached. *)
  let east_7900 = expected_hold ~degrees:90. 7900 in
  let result, calls, mashes, logs =
    run_wall_walk ~clear_battles:true
      ~confirm_results:[ true; false; true; true ]
      ~race_batches:[ stall_frames; stall_frames ]
      walk
  in
  let settle = Input (Wire.Wait { wait_ms = 1500 }) in
  assert (result = Ok ());
  assert (
    calls
    = [
        Confirm;
        east_8000;
        Confirm;
        Confirm;
        east_7900;
        Confirm;
        settle;
        Confirm;
      ]);
  assert (mashes = 1);
  assert (List.mem "SwSh walk: wall reached." logs);
  (* Stall with control still free, but a trainer's "!" takes control during
     the settle: the stall was the trainer, not the wall, so the battle is
     cleared and the walk resumes to the real wall. *)
  let result, calls, mashes, _ =
    run_wall_walk ~clear_battles:true
      ~confirm_results:[ true; true; false; true; true; true ]
      ~race_batches:[ stall_frames; stall_frames ]
      walk
  in
  assert (result = Ok ());
  assert (
    calls
    = [
        Confirm;
        east_8000;
        Confirm;
        settle;
        Confirm;
        Confirm;
        east_7900;
        Confirm;
        settle;
        Confirm;
      ]);
  assert (mashes = 1)

let assert_no_wall = function
  | Error
      (Story.Checkpoint
         {
           reason = Swsh_engine.Failure.Handler { code = "walk_no_wall"; _ };
           _;
         }) ->
      ()
  | Error f -> failwith (Story.failure_to_string f)
  | Ok () -> failwith "expected walk_no_wall"

let test_wall_walk_exhausted () =
  let wall_walk : Swsh_rules.walk =
    {
      legs = [ { angle_deg = 90.0; walk_ms = 8000 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = true;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  (* Legs run out without hitting a wall -> fails with walk_no_wall. *)
  let result, _, mashes, _ =
    run_wall_walk ~clear_battles:false ~confirm_results:[ true ]
      ~race_batches:[ [] ] wall_walk
  in
  assert (mashes = 0);
  assert_no_wall result;
  (* Non-wall walk whose legs finish normally still succeeds. *)
  let result, _, _, _ =
    run_wall_walk ~clear_battles:false ~confirm_results:[ true ]
      ~race_batches:[ [] ]
      { wall_walk with stop_on_wall = false }
  in
  assert (result = Ok ());
  (* Battle at the end of the last leg leaves no legs for resume_after_clear:
     a wall-ending walk must fail rather than falsely succeeding. *)
  let result, _, mashes, _ =
    run_wall_walk ~clear_battles:true ~confirm_results:[ true ]
      ~race_batches:[ [] ] ~screens:[ Battle ] wall_walk
  in
  assert (mashes = 1);
  assert_no_wall result;
  (* Same battle-at-end on a non-wall walk still succeeds. *)
  let result, _, mashes, _ =
    run_wall_walk ~clear_battles:true ~confirm_results:[ true ]
      ~race_batches:[ [] ] ~screens:[ Battle ]
      { wall_walk with stop_on_wall = false }
  in
  assert (mashes = 1);
  assert (result = Ok ())

(* A battle-clearing walk to a wall checks control at its start, at the stall
   and after the settle: with the Y-Comm icon on screen no check presses X,
   without it each opens and closes the X menu. *)
let test_wall_walk_reads_y_comm_icon () =
  let walk : Swsh_rules.walk =
    {
      legs = [ { angle_deg = 90.0; walk_ms = 8000 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = true;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let presses_with ~y_comm_icon =
    let menu, presses = fake_menu_steps ~y_comm_icon () in
    let result, _, mashes, logs =
      run_wall_walk
        ~confirm:(fun () -> Swsh_autostory.Menu_control.confirm_control menu)
        ~clear_battles:true ~confirm_results:[]
        ~race_batches:[ stalled_frames ~start_ms:0.0 12 ]
        walk
    in
    assert (result = Ok ());
    assert (mashes = 0);
    assert (List.mem "SwSh walk: wall reached." logs);
    List.rev !presses
  in
  assert (presses_with ~y_comm_icon:true = []);
  assert (presses_with ~y_comm_icon:false = Wire.[ X; B; X; B; X; B ])

let turn_left_event : Plan.event =
  {
    id = "face_dirt";
    kind = Plan.Game (Turn_camera { deg = -25 });
    way = None;
    why = "standing turn after the walk";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let test_turn_after_walk_clears_battle () =
  let walk : Swsh_rules.walk =
    {
      legs = [ { angle_deg = 0.0; walk_ms = 2000 } ];
      style = Free_camera;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let ride = expected_hold ~degrees:0. 2000 in
  let turn =
    match Swsh_autostory.Camera_turn.turn ~deg:(-25) with
    | Ok press -> Input press
    | Error cause -> failwith cause.detail
  in
  let run_turn confirm_results =
    run_wall_walk ~after:[ turn_left_event ] ~clear_battles:true
      ~confirm_results ~race_batches:[] walk
  in
  (* No battle: one more control read after the turn and nothing else. *)
  let result, calls, mashes, _ = run_turn [ true; true ] in
  assert (result = Ok ());
  assert (calls = [ Confirm; ride; turn; Confirm ]);
  assert (mashes = 0);
  (* The walk ends Done as a battle starts: the turn is lost in its intro, so
     the battle is cleared and the turn made again. *)
  let result, calls, mashes, logs = run_turn [ true; false; true ] in
  assert (result = Ok ());
  assert (calls = [ Confirm; ride; turn; Confirm; turn; Confirm ]);
  assert (mashes = 1);
  assert (
    List.mem "SwSh turn: battle took control; clearing and turning again." logs)

(* A Rotom Bike ride in rain: motion flow reads too faint to count progress
   (response under r_min) for [ride_ms], then a wild battle's charge stops the
   bike and the stall window (300 ms) runs out. *)
let faint_then_stalled ~ride_ms =
  let faint : Wire.Motion_flow.t =
    {
      dx = 0.0;
      dy = 0.0;
      speed = 0.0;
      div = 0.0;
      response = 0.1;
      coherence = 0.0;
      dt_ms = 60.0;
      cells = None;
    }
  in
  let faint_frames =
    List.init (ride_ms / 50) (fun i ->
        Walk.{ at_ms = Float.of_int (i * 50); flow = Some faint; area = None })
  in
  faint_frames @ stalled_frames ~start_ms:(Float.of_int ride_ms) 12

let ride_walk legs : Swsh_rules.walk =
  {
    legs =
      List.map
        (fun walk_ms -> { Engine_rules.Stick_leg.angle_deg = 0.0; walk_ms })
        legs;
    style = Free_camera;
    endpoint = None;
    stop_on_wall = false;
    stop_on_area = false;
    stall_check = true;
    wait_before_ms = 0;
    earliest_end_ms = 0;
    area = None;
  }

(* Issue #1112: a battle partway through a timed free-camera leg resumes with
   only the time left of that leg, then the legs after it, not the whole leg
   again. *)
let test_battle_resumes_rest_of_leg () =
  let ride ms = expected_hold ~degrees:0. ms in
  let ride_with_battle ~ride_ms legs =
    run_wall_walk ~clear_battles:true ~confirm_results:[ true; false; true ]
      ~race_batches:[ faint_then_stalled ~ride_ms ]
      (ride_walk legs)
  in
  (* The stall ends 300 ms after the bike stopped at 7950 ms: 1050 ms of the
     9 s leg are left, then all of the 3 s one. *)
  let result, calls, mashes, logs =
    ride_with_battle ~ride_ms:8000 [ 9000; 3000 ]
  in
  assert (result = Ok ());
  assert (calls = [ Confirm; ride 9000; Confirm; Confirm; ride 1050; ride 3000 ]);
  assert (mashes = 1);
  assert (
    List.mem
      "SwSh walk: cutscene or trainer interrupted; clearing and resuming." logs);
  (* The charge comes as the leg's time runs out: nothing is left of it, so the
     walk goes on with the next leg. *)
  let result, calls, mashes, _ =
    ride_with_battle ~ride_ms:2000 [ 2000; 3000 ]
  in
  assert (result = Ok ());
  assert (calls = [ Confirm; ride 2000; Confirm; Confirm; ride 3000 ]);
  assert (mashes = 1);
  (* No battle: every leg ridden whole, once. *)
  let result, calls, mashes, _ =
    run_wall_walk ~clear_battles:true ~confirm_results:[] ~race_batches:[]
      (ride_walk [ 9000; 3000 ])
  in
  assert (result = Ok ());
  assert (calls = [ Confirm; ride 9000; ride 3000 ]);
  assert (mashes = 0)

let test_stall_check_args () =
  let leg = `List [ `List [ `Int 0; `Int 200 ] ] in
  let args = [ ("legs", leg); ("end", `String "dialog") ] in
  let decode name fields =
    match Swsh_plan_format.action_of_plan ~game:"swsh" name with
    | None -> failwith ("missing decoder " ^ name)
    | Some decode -> decode ~where:"args." fields
  in
  (match decode "walk" args with
  | Ok (Swsh_rules.Action.Walk { stall_check = true; _ }) -> ()
  | Ok _ -> failwith "expected the stall check on by default"
  | Error reason -> failwith reason);
  (match decode "walk" (("stall_check", `Bool false) :: args) with
  | Ok (Swsh_rules.Action.Walk ({ stall_check = false; _ } as walk)) ->
      assert (
        String.ends_with ~suffix:"without stall check"
          (Swsh_rules.Action.to_string (Walk walk)))
  | Ok _ -> failwith "expected stall_check false"
  | Error reason -> failwith reason);
  (match
     decode "walk_clearing_battles"
       [ ("legs", leg); ("end", `String "done"); ("stall_check", `Bool false) ]
   with
  | Ok (Swsh_rules.Action.Walk_clearing_battles { stall_check = false; _ }) ->
      ()
  | Ok _ -> failwith "expected walk_clearing_battles with stall_check false"
  | Error reason -> failwith reason);
  check_walk_args
    [ ("legs", leg); ("end", `String "wall"); ("stall_check", `Bool false) ]
    "args.stall_check cannot be false with end wall";
  check_walk_args (("stall_check", `String "no") :: args) "args.stall_check"

let () =
  let right = expected_hold ~degrees:90. 100 in
  let up = expected_hold ~degrees:0. 250 in
  let tail = expected_hold ~degrees:0. 100 in
  let fade = Walk.Endpoint Fade_black in
  assert (
    run [ Overworld; fade; fade ] = (Ok (), [ Confirm; right; up; up; Save ]));
  check_error "approach: walk_no_end"
    (run [ Overworld; Overworld; Overworld; Overworld ])
    [ Confirm; right; up; up; tail ];
  check_error "approach: walk_unknown_screen"
    (run [ Overworld; Unknown ])
    [ Confirm; right; up ];
  check_error "approach: battle_on_screen" (run [ Battle ]) [ Confirm; right ];
  check_error "approach: walk_wrong_end"
    (run [ Overworld; Endpoint Dialog ])
    [ Confirm; right; up ];
  check_error "approach: walk_not_free" (run ~free:false []) [ Confirm ];
  check_error "SwSh start pose did not match" (run ~start:entrance []) [];
  check_error "end:"
    (run ~finish:route [ Overworld; fade; fade ])
    [ Confirm; right; up; up; Save ];
  let leg ms = `List [ `List [ `Int 0; `Int ms ] ] in
  let args = [ ("legs", leg 200); ("end", `String "fade_black") ] in
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode -> (
      match
        decode ~where:"args." (("style", `String "free_camera") :: args)
      with
      | Ok (Swsh_rules.Action.Walk { style = Free_camera; _ }) -> ()
      | Ok _ -> failwith "expected free_camera walk style"
      | Error reason -> failwith reason));
  (* A leg is [angle, ms]: a third or fourth number (the camera stick once
     held with it) is refused. *)
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode ->
      List.iter
        (fun extra ->
          let legs = `List [ `List ([ `Int 0; `Int 300 ] @ extra) ] in
          match
            decode ~where:"args."
              [
                ("legs", legs);
                ("end", `String "done");
                ("style", `String "free_camera");
              ]
          with
          | Error reason ->
              assert (String.ends_with ~suffix:"with turn_camera." reason)
          | Ok _ -> failwith "a leg with a camera stick must be refused")
        [ [ `Float (-1.) ]; [ `Int 0; `Float 0.5 ] ]);
  (* turn_camera takes only deg; a tilt's y and hold_ms are refused. *)
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "turn_camera" with
  | None -> failwith "missing turn_camera decoder"
  | Some decode -> (
      (match decode ~where:"args." [ ("deg", `Int (-117)) ] with
      | Ok (Swsh_rules.Action.Turn_camera { deg = -117 }) -> ()
      | Ok _ -> failwith "expected a camera turn"
      | Error reason -> failwith reason);
      (match decode ~where:"args." [ ("deg", `Int 0) ] with
      | Error reason ->
          assert (String.ends_with ~suffix:"deg must be nonzero." reason)
      | Ok _ -> failwith "a zero turn must be refused");
      (match decode ~where:"args." [ ("deg", `String "90") ] with
      | Error reason ->
          assert (String.ends_with ~suffix:"not an integer." reason)
      | Ok _ -> failwith "a string deg must be refused");
      (match decode ~where:"args." [ ("x", `Int 1); ("hold_ms", `Int 300) ] with
      | Error _ -> ()
      | Ok _ -> failwith "x must be refused");
      (match
         decode ~where:"args." [ ("y", `Float 0.7); ("hold_ms", `Int 200) ]
       with
      | Error reason ->
          assert (String.ends_with ~suffix:"no longer tilts." reason)
      | Ok _ -> failwith "a tilt must be refused");
      match
        decode ~where:"args." [ ("deg", `Int 30); ("hold_ms", `Int 200) ]
      with
      | Error reason ->
          assert (String.ends_with ~suffix:"no longer tilts." reason)
      | Ok _ -> failwith "deg with hold_ms must be refused"));
  (* mash_until_overworld: an optional timeout_ms, for long battle runs. *)
  (match
     Swsh_plan_format.action_of_plan ~game:"swsh" "mash_until_overworld"
   with
  | None -> failwith "missing mash decoder"
  | Some decode -> (
      (match decode ~where:"args." [ ("timeout_ms", `Int 900_000) ] with
      | Ok
          (Swsh_rules.Action.Mash_until_overworld
             { b_after_a = false; timeout_ms = Some 900_000 }) ->
          ()
      | Ok _ -> failwith "expected a 900 s mash"
      | Error reason -> failwith reason);
      match decode ~where:"args." [] with
      | Ok (Swsh_rules.Action.Mash_until_overworld { timeout_ms = None; _ }) ->
          ()
      | Ok _ -> failwith "expected the default mash timeout"
      | Error reason -> failwith reason));
  (* area: a measured banner's name; any other is refused at load. *)
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode -> (
      match
        decode ~where:"args." (("area", `String "Bridge Field") :: args)
      with
      | Ok (Swsh_rules.Action.Walk { area = Some "Bridge Field"; _ }) -> ()
      | Ok _ -> failwith "expected a Bridge Field walk"
      | Error reason -> failwith reason));
  check_walk_args (("area", `String "Hammerlocke") :: args) "args.area";
  (* end area: the walk stops on its area's banner, so it needs an area. *)
  (match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> failwith "missing walk decoder"
  | Some decode -> (
      match
        decode ~where:"args."
          [
            ("legs", leg 200);
            ("end", `String "area");
            ("area", `String "Bridge Field");
          ]
      with
      | Ok
          (Swsh_rules.Action.Walk
             { endpoint = None; stop_on_wall = false; stop_on_area = true; _ })
        ->
          ()
      | Ok _ -> failwith "expected a walk that ends at its area"
      | Error reason -> failwith reason));
  check_walk_args
    [ ("legs", leg 200); ("end", `String "area") ]
    "args.end area needs an area";
  check_walk_args
    [ ("legs", leg 200); ("end", `String "town") ]
    "args.end must be fade_white, fade_black, dialog, prompt, wall, area or \
     done";
  check_walk_args (("style", `String "face_then_walk") :: args) "args.style";
  check_walk_args (("earliest_end_ms", `Int 201) :: args) "args.earliest_end_ms";
  check_walk_args [ ("legs", leg 0); ("end", `String "fade_black") ] "args.legs";
  check_walk_args [ ("legs", leg 200) ] "args.end";
  (* align_camera: the plan declares its landmark, matched by colour difference
     unless it says ncc with a min_score (and optional scales, each 0.5-2.0,
     none repeated, ncc only); a tolerance under half the shortest
     tap's movement, a template outside the assets folder, or a score that does
     not go with its match is refused. *)
  let landmark ?(template = "clock.png") ?(tolerance = 30) () =
    [
      ("template", `String template);
      ( "area",
        `Assoc
          [ ("x", `Int 400); ("y", `Int 40); ("w", `Int 1100); ("h", `Int 360) ]
      );
      ("target_x", `Int 882);
      ("tolerance_px", `Int tolerance);
    ]
  in
  let align_camera args =
    match Swsh_plan_format.action_of_plan ~game:"swsh" "align_camera" with
    | None -> failwith "missing align_camera decoder"
    | Some decode -> decode ~where:"args." args
  in
  (match align_camera (landmark ()) with
  | Ok (Swsh_rules.Action.Align_camera { landmark }) ->
      assert (
        landmark.target_x = 882
        && landmark.matcher = Colour_mse { max_score = 0.012 })
  | Ok _ -> failwith "expected align_camera"
  | Error reason -> failwith reason);
  (match
     align_camera
       (("match", `String "ncc") :: ("min_score", `Float 0.5) :: landmark ())
   with
  | Ok (Swsh_rules.Action.Align_camera { landmark }) ->
      assert (landmark.matcher = Grey_ncc { min_score = 0.5; scales = [ 1. ] })
  | Ok _ -> failwith "expected align_camera"
  | Error reason -> failwith reason);
  (match
     align_camera
       (("match", `String "ncc")
       :: ("min_score", `Float 0.5)
       :: ("scales", `List [ `Float 0.85; `Int 1; `Float 1.15 ])
       :: landmark ())
   with
  | Ok (Swsh_rules.Action.Align_camera { landmark }) ->
      assert (
        landmark.matcher
        = Grey_ncc { min_score = 0.5; scales = [ 0.85; 1.; 1.15 ] })
  | Ok _ -> failwith "expected align_camera"
  | Error reason -> failwith reason);
  List.iter
    (fun args ->
      match align_camera args with
      | Ok _ -> failwith "bad align_camera args accepted"
      | Error _ -> ())
    [
      landmark ~tolerance:12 ();
      landmark ~template:"../clock.png" ();
      landmark ~template:"clock.jpg" ();
      ("extra", `Int 1) :: landmark ();
      ("match", `String "ncc") :: landmark ();
      ("match", `String "ncc") :: ("min_score", `Float 1.5) :: landmark ();
      ("match", `String "ncc")
      :: ("min_score", `Float 0.5)
      :: ("max_score", `Float 0.01)
      :: landmark ();
      ("min_score", `Float 0.5) :: landmark ();
      ("match", `String "sad") :: landmark ();
      ("scales", `List [ `Float 0.85 ]) :: landmark ();
      ("match", `String "ncc")
      :: ("min_score", `Float 0.5)
      :: ("scales", `List [])
      :: landmark ();
      ("match", `String "ncc")
      :: ("min_score", `Float 0.5)
      :: ("scales", `List [ `Float 0.3 ])
      :: landmark ();
      ("match", `String "ncc")
      :: ("min_score", `Float 0.5)
      :: ("scales", `List [ `Float 1.; `Int 1 ])
      :: landmark ();
      ("match", `String "ncc")
      :: ("min_score", `Float 0.5)
      :: ("scales", `Float 1.)
      :: landmark ();
    ];
  (* Obstacle stall recovery: leg 1 stalls on slice 2, confirm_control succeeds,
     Story_checkpoint prepends a 600 ms +60 deg sidestep and resumes the
     remaining leg until Fade_black. *)
  let stall_slice1 = stalled_frames ~start_ms:0.0 5 in
  let stall_slice2 = stalled_frames ~start_ms:250.0 6 in
  let sidestep = expected_hold ~degrees:60. 600 in
  (* Before checking control, a walk with an endpoint looks for it 6 times,
     200 ms apart: a door holds the player still before its fade. *)
  let grace_reads = List.init 6 (fun _ -> Walk.Overworld) in
  let grace = List.init 5 (fun _ -> Input (Wire.Wait { wait_ms = 200 })) in
  assert (
    run
      ~race_batches:[ []; stall_slice1; stall_slice2; []; []; [] ]
      (grace_reads @ [ Overworld; Overworld; Overworld; Overworld; fade ])
    = ( Ok (),
        [ Confirm; right; up; up ] @ grace
        @ [ Confirm; Confirm; sidestep; up; up; Save ] ));
  (* The door's fade shows during the grace polls: the walk ends there, no
     sidestep. *)
  assert (
    run
      ~race_batches:[ []; stall_slice1; stall_slice2 ]
      [ Overworld; Overworld; Overworld; fade ]
    = ( Ok (),
        [ Confirm; right; up; up; Input (Wire.Wait { wait_ms = 200 }); Save ] ));
  (* Transition/cutscene completion: leg 1 stalls on slice 2 and confirm_control
     fails on a non-battle walk with an endpoint -> treated as endpoint reached. *)
  assert (
    run ~confirm_results:[ true; false ]
      ~race_batches:[ []; stall_slice1; stall_slice2 ]
      (grace_reads @ [ Overworld; Overworld ])
    = (Ok (), [ Confirm; right; up; up ] @ grace @ [ Confirm; Save ]));
  test_use_potion ();
  test_walk_clearing_battles_endpoint_during_stall ();
  test_walk_clearing_battles_dialog_on_the_way ();
  test_walk_clearing_battles_early_fade ();
  test_wall_arrival ();
  test_wall_walk_exhausted ();
  test_wall_walk_reads_y_comm_icon ();
  test_turn_after_walk_clears_battle ();
  test_battle_resumes_rest_of_leg ();
  test_stall_check_args ()
