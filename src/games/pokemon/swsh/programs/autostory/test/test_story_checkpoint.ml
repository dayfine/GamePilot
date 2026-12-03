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
      Walk.{ at_ms; flow = Some flow })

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
          (fun cmd ~stop ->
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
        mash_until_overworld = (fun ~flee:_ ~b_after_a:_ -> unsupported "mash");
        open_menu = (fun () -> unsupported "open_menu");
        game_actions = [];
        run_builtin;
        save = (fun () -> unsupported "save");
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
  check_walk_args (("style", `String "face_then_walk") :: args) "args.style";
  check_walk_args (("earliest_end_ms", `Int 201) :: args) "args.earliest_end_ms";
  check_walk_args [ ("legs", leg 0); ("end", `String "fade_black") ] "args.legs";
  check_walk_args [ ("legs", leg 200) ] "args.end";
  (* Obstacle stall recovery: leg 1 stalls on slice 2, confirm_control succeeds,
     Story_checkpoint prepends a 600 ms +60 deg sidestep and resumes the
     remaining leg until Fade_black. *)
  let stall_slice1 = stalled_frames ~start_ms:0.0 5 in
  let stall_slice2 = stalled_frames ~start_ms:250.0 6 in
  let sidestep = expected_hold ~degrees:60. 600 in
  assert (
    run
      ~race_batches:[ []; stall_slice1; stall_slice2; []; [] ]
      [ Overworld; Overworld; Overworld; fade ]
    = (Ok (), [ Confirm; right; up; up; Confirm; Confirm; sidestep; up; Save ]));
  (* Transition/cutscene completion: leg 1 stalls on slice 2 and confirm_control
     fails on a non-battle walk with an endpoint -> treated as endpoint reached. *)
  assert (
    run ~confirm_results:[ true; false ]
      ~race_batches:[ []; stall_slice1; stall_slice2 ]
      [ Overworld; Overworld ]
    = (Ok (), [ Confirm; right; up; up; Confirm; Save ]))
