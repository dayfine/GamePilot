(* gamepilot run PROGRAM|DIR/PLANS --from ID --to ID ... --make-room MAP

   Room in the party before the chain (Frlg_checkpoints.Make_room): the party
   read as a shadow plan, then, when the room policy deposits anyone, the
   generated checkpoint 00-make-room (Fly to the Center nearest MAP, deposit)
   written with the chain's plans into "<runs>/<ID>-make-room/plans" and the
   series run from it, like any checkpoint. *)

module Pf = Preflight_command
module M = Frlg_checkpoints.Make_room
module R = Room_policy
module Pr = Frlg_checkpoints.Party_room
module Cr = Frlg_checkpoints.Checkpoint_run

let ( let* ) = Result.bind

(* rwxr-xr-x: 00-make-room's plan folder. *)
let dir_perm = 0o755
let state (setup : Pf.setup) id = Filename.concat setup.states (id ^ ".start.ss")

(* mGBA: 00-make-room starts from its own state, else from the chain's first. *)
let ensure_start (setup : Pf.setup) from_id =
  let own = state setup M.id and first = state setup from_id in
  match Daemon_process.target_backend setup.target with
  | Daemon_process.Mgba _ when Sys.file_exists own -> Ok ()
  | Daemon_process.Mgba _ when Sys.file_exists first ->
      Repo_io.File_io.result (fun () ->
          Run_record.copy_file ~src:first ~dst:own)
  | Daemon_process.Mgba _ -> Error ("no start state " ^ first)
  | Daemon_process.Switch _ -> Ok ()

let knows_fly (m : R.member) =
  Option.fold ~none:false ~some:(List.mem "fly") m.moves

let room ~at need members =
  let* towns = Frlg_actions.Fly_towns.load () in
  let* places = Frlg_places.Place_table.load () in
  let* world = Cr.load_world () in
  let* center = M.nearest_center towns ~places ~maps:world.maps at in
  let* deposits = R.choose (Pr.rules need) (Pr.precondition need) members in
  let* () =
    if List.exists knows_fly members then Ok () else Error "no member knows Fly"
  in
  Ok
    ( deposits,
      {
        M.center;
        deposits;
        party = members;
        needed_moves = List.sort_uniq compare ("fly" :: need.Pr.moves);
      } )

let copy_plan ~route ~plan_dir dir id =
  let src = Plan_dir.plan_file_for ~route ~plan_dir id in
  let dst = Filename.concat dir (id ^ Plan_dir.plan_suffix) in
  Run_record.copy_file ~src ~dst

let write_route_manifest dir ids route =
  let routes_dir = Filename.concat dir "routes" in
  Sys.mkdir routes_dir dir_perm;
  let json = `List (List.map (fun id -> `String id) ids) in
  Yojson.Safe.to_file (Filename.concat routes_dir (route ^ ".json")) json

let write_plans_to ~route ~plan_dir ~ids dir room () =
  Sys.mkdir dir dir_perm;
  List.iter (copy_plan ~route ~plan_dir dir) ids;
  Yojson.Safe.to_file
    (Filename.concat dir (M.id ^ Plan_dir.plan_suffix))
    (M.room_plan room);
  Option.iter (write_route_manifest dir (M.id :: ids)) route

(* The chain's plans from [from_id] on copied beside 00-make-room's: each plan
   is resolved through [route] first, and [routes/<route>.json] keeps route
   order when a route manifest is active. *)
let write_plans ?route ~plan_dir ~from_id dir room =
  let* all = Plan_dir.checkpoint_ids_for ~route plan_dir in
  let* from_id = Plan_dir.resolve all from_id in
  let ids = Plan_dir.drop_until from_id all in
  Repo_io.File_io.result (write_plans_to ~route ~plan_dir ~ids dir room)

let say lines line =
  print_endline ("[Make room] " ^ line);
  lines := line :: !lines

(* The party read, the policy's pick and 00-make-room's plans in [record]. *)
let decide ?route ~plan_dir ~from_id ~at need (record : Run_record.t) say
    members =
  List.iter (fun m -> say (R.member_to_string m)) members;
  let* deposits, room = room ~at need members in
  say (R.plan_to_string deposits);
  if deposits = [] then Ok None
  else
    let dir = Filename.concat record.dir "plans" in
    let* () = write_plans ?route ~plan_dir ~from_id dir room in
    say (M.id ^ ": Fly to " ^ room.center.town.name ^ ", in " ^ dir);
    Ok (Some dir)

let action f : Pokemon_engine.Game.game_action = fun _ _ -> f ()

let failed code why =
  Error (Pokemon_engine.Failure.cause ~repeats:true code why)

let soft_reset setup ~picture result log () =
  let expectation =
    Switch.Initial_screen.In_game_or_resume setup.Pf.home_tile
  in
  match Pf.reload setup ~picture ~expectation M.id log with
  | Ok () -> Ok ()
  | Error e ->
      result := Error ("could not return to the save: " ^ e);
      failed "not_back" e

let read_members members result log () =
  match Frlg_checkpoints.Postcondition_reads.party_summary ~log with
  | Some read ->
      members := read;
      Ok ()
  | None ->
      result := Error "the party's summaries did not read";
      failed "not_read" "the party's summaries did not read"

let plan_deposit decide members result say log () =
  let both line =
    say line;
    log line
  in
  result := decide both !members;
  Result.fold ~ok:(fun _ -> Ok ()) ~error:(failed "no_room") !result

(* The shadow plan's steps (Frlg_checkpoints.Shadow_plan.make_room_steps); the
   party read and the decision in [result]. *)
let actions (setup : Pf.setup) ~picture decide result say log =
  let members = ref [] in
  [
    ("soft_reset", action (soft_reset setup ~picture result log));
    ("read_party", action (read_members members result log));
    ("plan_deposit", action (plan_deposit decide members result say log));
  ]

let shadow_plan =
  Frlg_checkpoints.Shadow_plan.plan ~id:M.id ~title:"make room: the party read"
    Frlg_checkpoints.Shadow_plan.make_room_steps

let run_shadow setup ~picture world decide result say log () =
  match
    Frlg_checkpoints.Plan_watch.run_shadow ~mode:"preflight" ~log world
      shadow_plan
      (actions setup ~picture decide result say)
  with
  | Ok () -> !result
  | Error f when Result.is_ok !result ->
      Error (Pokemon_engine.Failure.to_string f)
  | Error _ -> !result

(* In the session: the shadow plan through the checkpoint runner, on the
   page. *)
let session setup world decide say log (backend : Wire.backend) =
  let picture = backend.viewport in
  let result = ref (Error "the party read did not finish") in
  Daemon_run.guard_session
    ~on_stop:(fun reason ->
      log ("[Make room] " ^ reason);
      Error reason)
    ~on_raised:(fun e -> Error ("raised: " ^ Printexc.to_string e))
    (run_shadow setup ~picture world decide result say log)

let failed_result ({ at; reason; _ } : Daemon_run.failed) =
  match at with
  | "daemon" -> Error ("daemon: " ^ reason)
  | "session" -> Error reason
  | _ -> Error (at ^ ": " ^ reason)

let party setup world record decide say log =
  Pf.run_session setup record ~checkpoint:M.id ~failed:failed_result
    (session setup world decide say log)

let ending = function
  | Ok _ -> Run_record.{ result = "pass"; at = ""; reason = "" }
  | Error why -> { result = "fail"; at = "make-room"; reason = why }

let finish_run setup run lines result =
  Result.iter_error (say lines) result;
  let summary = String.concat "\n" (List.rev !lines) in
  Run_record.finish ~runs_dir:setup.Pf.runs_dir run ~summary (ending result)

(* A pre-flight run of 00-make-room's own ("<date>-00-make-room-preflight-<n>"). *)
let prepare ?route ~plan_dir ~from_id ~to_id ~at (setup : Pf.setup) =
  let route =
    match route with
    | Some _ as r -> r
    | None -> Plan_dir.route_of_options ~plan_dir setup.options
  in
  let* all = Plan_dir.checkpoint_ids_for ~route plan_dir in
  let* resolved_from = Plan_dir.resolve all from_id in
  let* plans =
    Pf.chain_plans ?route ~options:setup.options ~plan_dir
      ~from_id:resolved_from ~to_id ()
  in
  let* need = Pr.chain_need plans in
  let* () = ensure_start setup resolved_from in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let* run =
    Run_record.start ~runs_dir:setup.runs_dir setup.info ~checkpoint:M.id
      ~mode:"preflight"
  in
  let lines = ref [] in
  let result = ref (Error "make-room aborted") in
  let finish outcome =
    result := Option.value outcome ~default:(Error "make-room aborted");
    finish_run setup run lines !result
  in
  let decider =
    decide ?route ~plan_dir ~from_id:resolved_from ~at need run.record
  in
  Pf.with_run_log run.record ~finish (fun log ->
      party setup world run.record decider (say lines) log);
  !result

(* --make-room: 00-make-room first when the party needs room, from its plan dir. *)
let with_room ?route ~plan_dir ~from_id ~to_id make_room setup =
  match make_room with
  | None -> Ok (plan_dir, from_id)
  | Some at -> (
      let* dir =
        prepare ?route ~plan_dir ~from_id ~to_id:(Some to_id) ~at setup
      in
      match dir with
      | None -> Ok (plan_dir, from_id)
      | Some dir -> Ok (dir, M.id))
