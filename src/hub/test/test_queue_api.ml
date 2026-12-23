(* Queue_api: the queue folders read for the hub. Real files under a temporary
   folder, this process as the live producer, and a real claim. *)

open OUnit2
open Matchers
open Ui_hub
module Q = Program_sequence.Queue_format
module S = Program_sequence.Queue_state
module Claim = Console_claim.Claim

let spec_text =
  {|{"format": "gamepilot-queue/1", "id": "q", "title": "Dex",
     "items": [{"id": "egg", "program": "p", "checkpoint": "egg"},
               {"id": "a", "program": "p", "checkpoint": "c-a"}]}|}

let queue = Result.get_ok (Q.of_json (Yojson.Safe.from_string spec_text))

let egg_done =
  let st = S.init ~run_id:"r" queue in
  let pass (s : S.entry_state) =
    if s.id = "egg" then { s with status = S.Passed; tries = 1 } else s
  in
  { st with entries = List.map pass st.entries }

let rec make_dirs dir =
  if not (Sys.file_exists dir) then (
    make_dirs (Filename.dirname dir);
    Sys.mkdir dir 0o755)

let write path text =
  make_dirs (Filename.dirname path);
  Out_channel.with_open_text path (fun out ->
      Out_channel.output_string out text)

let write_queue runs_dir run_id st =
  let file name =
    List.fold_left Filename.concat runs_dir [ "queues"; run_id; name ]
  in
  write (file "spec.json") spec_text;
  write (file "queue.json") (Yojson.Safe.to_string (S.to_json st))

let listed runs_dir =
  Queue_api.list_json ~runs_dir
    ~claims_root:(Filename.concat runs_dir ".consoles")

let strings list wanted json =
  let open Yojson.Safe.Util in
  json |> member list |> to_list
  |> List.map (fun run ->
         List.map (fun k -> run |> member k |> to_string_option) wanted)

let are_rows = equal_to ~printer:[%show: string option list list]

(* A pid no process has: above every system's largest. *)
let dead_pid = 99_999_999

let test_api_liveness _ =
  skip_if Sys.win32 "no ps";
  let dir = Filename.temp_dir "queue_api_" "" in
  write_queue dir "killed" (S.run_by ~pid:dead_pid egg_done);
  write_queue dir "live" (S.run_by ~pid:(Unix.getpid ()) egg_done);
  write
    (Filename.concat dir ".watch/series/live-2.json")
    {|{"series": "live-2", "started_ms": 5, "result": "running", "run": "r"}|};
  write
    (Filename.concat dir ".watch/series/live-3.json")
    {|{"series": "live-3", "started_ms": 1, "result": "fail"}|};
  assert_that
    (strings "queues"
       [ "run_id"; "state"; "series_id"; "run_folder" ]
       (listed dir))
    (are_rows
       [
         [ Some "live"; Some "running"; Some "live-2"; Some "r" ];
         [ Some "killed"; Some "not_running"; None; None ];
       ])

let test_api_claim _ =
  let dir = Filename.temp_dir "queue_api_" "" in
  write_queue dir "claimed" egg_done;
  let held =
    Claim.take
      ~root:(Filename.concat dir ".consoles")
      "console-b" ~kind:Console_claim.Claim_record.Run ~id:"claimed"
      ~owner:"test"
  in
  let rows = strings "queues" [ "state"; "console" ] (listed dir) in
  Result.iter Claim.release held;
  assert_that rows (are_rows [ [ Some "running"; Some "console-b" ] ])

let test_api_unreadable _ =
  let dir = Filename.temp_dir "queue_api_" "" in
  write_queue dir "good" egg_done;
  write (Filename.concat dir "queues/no-spec/queue.json") "{}";
  write_queue dir "torn" egg_done;
  write (Filename.concat dir "queues/torn/queue.json") "{\"run_id\": ";
  let json = listed dir in
  assert_that
    (strings "queues" [ "run_id" ] json)
    (are_rows [ [ Some "good" ] ]);
  assert_that
    (List.sort compare (strings "unreadable" [ "run_id" ] json))
    (are_rows [ [ Some "no-spec" ]; [ Some "torn" ] ])

let test_api_no_folder _ =
  assert_that
    (listed (Filename.temp_dir "queue_api_" ""))
    (equal_to ~printer:Yojson.Safe.to_string
       (`Assoc [ ("queues", `List []); ("unreadable", `List []) ]))

let () =
  run_test_tt_main
    ("queue_api"
    >::: [
           "a live pid runs, a dead one does not, the newest series links"
           >:: test_api_liveness;
           "a claim shows it live and its console" >:: test_api_claim;
           "a broken folder is listed as unreadable" >:: test_api_unreadable;
           "no queues folder is an empty list" >:: test_api_no_folder;
         ])
