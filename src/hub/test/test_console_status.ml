(* Console_status and the hub's claim routes: a console's claim in
   GET /api/consoles, a launch refused on a held console, and the console
   Stop path. Claims are taken in this process under a temp runs dir. *)

open OUnit2
open Matchers
open Ui_hub
module Claim = Console_claim.Claim

let temp_dir () =
  let dir = Filename.temp_file "hub_claims_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  dir

let mgba_console =
  {|{"id":"mgba","name":"Local mGBA","backend":"mgba","mgba_port":47810}|}

(* A hub over a temp runs dir with one mGBA console configured. *)
let with_hub body =
  let dir = temp_dir () in
  let mgr =
    Run_manager.create
      ~config_path:(Filename.concat dir "consoles.json")
      ~runs_dir:dir ()
  in
  ignore (Http_router.route mgr "POST" "/api/consoles" mgba_console);
  body dir mgr

let hold dir =
  Claim.take
    ~root:(Filename.concat dir ".consoles")
    "mgba" ~kind:Console_claim.Claim_record.Run ~id:"supplies-1" ~owner:"tester"

let member key = function `Assoc fs -> List.assoc_opt key fs | _ -> None

(* GET /api/consoles: the first console's [field]. *)
let console_field mgr field =
  let _, _, body = Http_router.route mgr "GET" "/api/consoles" "" in
  match member "consoles" (Yojson.Safe.from_string body) with
  | Some (`List (c :: _)) -> member field c
  | _ -> None

let test_free_claim _ =
  with_hub (fun _ mgr ->
      assert_that
        (console_field mgr "claim")
        (is_some_and (equal_to (`Assoc [ ("state", `String "free") ]))))

let test_held_status _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (console_field mgr "status")
        (is_some_and (equal_to (`String "running"))))

let test_held_owner _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (Option.bind (console_field mgr "claim") (member "owner"))
        (is_some_and (equal_to (`String "tester"))))

let test_no_token _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (Option.bind (console_field mgr "claim") (member "watch_token"))
        is_none)

let launch = {|{"console":"mgba","program":"frlg.supplies"}|}

let test_launch_refused _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      let code, _, _ = Http_router.route mgr "POST" "/api/runs" launch in
      assert_that code (equal_to 409))

let test_stop_free _ =
  with_hub (fun _ mgr ->
      let code, _, _ =
        Http_router.route mgr "POST" "/api/consoles/mgba/stop" ""
      in
      assert_that code (equal_to 404))

let path_case name path expected =
  name >:: fun _ ->
  assert_that
    (Console_stop_path.console_of_path path)
    (equal_to ~printer:[%show: (string * bool) option] expected)

let status_case name claim ~ready ~active expected =
  name >:: fun _ ->
  assert_that (Console_status.status ~claim ~ready ~active) (equal_to expected)

let session : Claim.state =
  Held
    {
      key = "b";
      holder =
        {
          kind = Session;
          id = "b-session";
          owner = "hub";
          pid = 1;
          since_ms = 0;
          daemon = None;
        };
      stop_asked_by = None;
    }

let () =
  run_test_tt_main
    ("console_status"
    >::: [
           "a free console's claim is free" >:: test_free_claim;
           "a held console reads running" >:: test_held_status;
           "a held console names its owner" >:: test_held_owner;
           "the claim's Stop token is not shown" >:: test_no_token;
           "a launch on a held console is a 409" >:: test_launch_refused;
           "Stop on a free console is a 404" >:: test_stop_free;
           path_case "a console's Stop path" "/api/consoles/b/stop"
             (Some ("b", false));
           path_case "?force=1 forces" "/api/consoles/b/stop?force=1"
             (Some ("b", true));
           path_case "a run's Stop path is not a console's"
             "/api/runs/run-1/stop" None;
           path_case "a nested ID is not a console" "/api/consoles/a/b/stop"
             None;
           status_case "a session reads session" session ~ready:true
             ~active:false "session";
           status_case "an unreadable claim reads held" (Held_unread "bad")
             ~ready:true ~active:false "held";
           status_case "a free console with a hub run reads running" Free
             ~ready:true ~active:true "running";
           status_case "a free unplugged console reads offline" Free
             ~ready:false ~active:false "offline";
         ])
