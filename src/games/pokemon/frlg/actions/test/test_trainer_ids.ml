(* Trainer_ids: the file's top-level ids, a console's own entry over them, and
   {!Trainer_ids.record} writing that entry while keeping the rest. Each test
   has its own config folder (GAMEPILOT_FRLG_CONFIG). *)

open OUnit2
open Matchers
open Frlg_actions

let ids_text (r : (Trainer_ids.t, string) result) =
  let id = Option.fold ~none:"-" ~some:string_of_int in
  match r with
  | Ok t -> Printf.sprintf "tid %s sid %s" (id t.tid) (id t.sid)
  | Error e -> "Error " ^ e

let is_ids s = equal_to ~printer:Fun.id s

(* One config folder for the whole run, set before OUnit starts (it refuses a
   test that changes the environment), and the environment's own ids cleared.
   The scenarios share it, so they run in order in one case. *)
let dir = Filename.temp_dir "trainer_ids" ""

let () =
  Unix.putenv "GAMEPILOT_FRLG_CONFIG" dir;
  Unix.putenv (Trainer_ids.env_var "tid") "";
  Unix.putenv (Trainer_ids.env_var "sid") ""

let file = Filename.concat dir Trainer_ids.config_file

(* trainer_ids.json holding [json], or none. *)
let fresh ?json () =
  if Sys.file_exists file then Sys.remove file;
  Option.iter
    (fun text ->
      Out_channel.with_open_bin file (fun out ->
          Out_channel.output_string out text))
    json

let shared = {|{"tid": 15287, "sid": 51290}|}

let scenarios =
  [
    ( "no console: the top-level ids",
      fun _ ->
        fresh ~json:shared ();
        assert_that
          (ids_text (Trainer_ids.load ()))
          (is_ids "tid 15287 sid 51290") );
    ( "a console without an entry: the top-level ids",
      fun _ ->
        fresh ~json:shared ();
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"B" ()))
          (is_ids "tid 15287 sid 51290") );
    ( "a recorded console: its entry, the others still the top-level ids",
      fun _ ->
        fresh ~json:shared ();
        assert_that
          (Trainer_ids.record ~console_id:"B" ~game:"firered" ~tid:1234
             ~sid:4321)
          (equal_to (Ok ()));
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"B" ()))
          (is_ids "tid 1234 sid 4321");
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ()))
          (is_ids "tid 15287 sid 51290");
        assert_that
          (ids_text (Trainer_ids.load ()))
          (is_ids "tid 15287 sid 51290") );
    ( "recording again replaces the console's entry, keeps another's",
      fun _ ->
        fresh ();
        ignore
          (Trainer_ids.record ~console_id:"A" ~game:"firered" ~tid:1 ~sid:2);
        ignore
          (Trainer_ids.record ~console_id:"B" ~game:"firered" ~tid:3 ~sid:4);
        ignore
          (Trainer_ids.record ~console_id:"B" ~game:"firered" ~tid:5 ~sid:6);
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ()))
          (is_ids "tid 1 sid 2");
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"B" ()))
          (is_ids "tid 5 sid 6") );
    ( "FireRed and LeafGreen on one console keep their own ids",
      fun _ ->
        fresh ~json:shared ();
        ignore
          (Trainer_ids.record ~console_id:"A" ~game:"firered" ~tid:1 ~sid:2);
        ignore
          (Trainer_ids.record ~console_id:"A" ~game:"leafgreen" ~tid:3 ~sid:4);
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ~game:"firered" ()))
          (is_ids "tid 1 sid 2");
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ~game:"leafgreen" ()))
          (is_ids "tid 3 sid 4");
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ()))
          (is_ids "tid 1 sid 2") );
    ( "a console's game without an entry: the top-level ids",
      fun _ ->
        fresh ~json:shared ();
        ignore
          (Trainer_ids.record ~console_id:"A" ~game:"leafgreen" ~tid:3 ~sid:4);
        assert_that
          (ids_text (Trainer_ids.load ~console_id:"A" ~game:"firered" ()))
          (is_ids "tid 15287 sid 51290") );
    ( "an id out of range is not written",
      fun _ ->
        fresh ();
        assert_that
          (Result.is_error
             (Trainer_ids.record ~console_id:"B" ~game:"firered" ~tid:70000
                ~sid:1))
          (equal_to ~printer:string_of_bool true) );
    ( "a consoles field that is no object is an error",
      fun _ ->
        fresh ~json:{|{"consoles": 3}|} ();
        assert_that
          (Result.is_error (Trainer_ids.load ~console_id:"B" ()))
          (equal_to ~printer:string_of_bool true) );
  ]

let () =
  run_test_tt_main
    ("trainer_ids"
    >::: [
           ( "top-level ids, console entries, record" >:: fun ctx ->
             List.iter (fun (_, case) -> case ctx) scenarios );
         ])
