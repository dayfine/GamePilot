(* Console_config capture_fourcc: JSON decoding (present, absent, null, and
   invalid values), JSON encoding (omitted when None, round-tripped when Some),
   and --capture-fourcc flag expansion. *)

open OUnit2
open Matchers
open Console_config

let switch_console ?capture_fourcc ?watch_port id =
  {
    id;
    name = "Console";
    backend =
      Switch
        {
          serial = Some "/dev/ttyACM0";
          capture = "/dev/video0";
          capture_fourcc;
        };
    watch_port;
  }

let switch_json ?fourcc () =
  let base =
    [
      ("id", `String "console-a");
      ("name", `String "Console A");
      ("backend", `String "switch");
      ("capture", `String "/dev/video0");
      ("serial", `String "/dev/ttyACM0");
    ]
  in
  let fields =
    match fourcc with
    | Some v -> base @ [ ("capture_fourcc", v) ]
    | None -> base
  in
  `Assoc [ ("consoles", `List [ `Assoc fields ]) ]

let fourcc_of = function
  | [ { backend = Switch { capture_fourcc; _ }; _ } ] -> Some capture_fourcc
  | _ -> None

let test_decode_present _ =
  List.iter
    (fun code ->
      assert_that
        (of_json (switch_json ~fourcc:(`String code) ()))
        (is_ok_and_holds
           (matching ~msg:"switch console" fourcc_of
              (is_some_and (equal_to code)))))
    [ "YUYV"; "MJPG"; "NV12"; "yuyv"; "Y16 " ]

let test_decode_absent_and_null _ =
  assert_that
    (of_json (switch_json ()))
    (is_ok_and_holds (matching ~msg:"switch console" fourcc_of is_none));
  assert_that
    (of_json (switch_json ~fourcc:`Null ()))
    (is_ok_and_holds (matching ~msg:"switch console" fourcc_of is_none))

let test_decode_invalid _ =
  let bad_strings =
    [ ""; "MJP"; "MJPGX"; "    "; " YUY"; "MJ\nG"; "\128\128\128\128" ]
  in
  List.iter
    (fun bad ->
      assert_that
        (of_json (switch_json ~fourcc:(`String bad) ()))
        (is_error_and_holds (contains_substring "capture_fourcc")))
    bad_strings;
  assert_that
    (of_json (switch_json ~fourcc:(`Int 123) ()))
    (is_error_and_holds (contains_substring "capture_fourcc is not a string"))

let test_encode_omits_when_none _ =
  let json = to_json [ switch_console "console-a" ] in
  let serialized = Yojson.Safe.to_string json in
  assert_that serialized
    (equal_to
       {|{"consoles":[{"id":"console-a","name":"Console","backend":"switch","capture":"/dev/video0","serial":"/dev/ttyACM0"}]}|})

let test_roundtrip_some _ =
  let dir = Filename.temp_dir "fourcc_cfg_" "" in
  let path = Filename.concat dir "consoles.json" in
  let console = switch_console ~capture_fourcc:"YUYV" "console-a" in
  assert_that (save ~path [ console ]) (is_ok_and_holds (equal_to ()));
  assert_that (load ~path ())
    (is_ok_and_holds (elements_are [ equal_to console ]));
  Sys.remove path;
  Sys.rmdir dir

let test_run_args_and_expand _ =
  let without = switch_console "console-a" in
  let with_yuyv = switch_console ~capture_fourcc:"YUYV" "console-a" in
  assert_that (to_run_args without)
    (elements_are
       (List.map equal_to
          [
            "--backend";
            "switch";
            "--capture";
            "/dev/video0";
            "--serial";
            "/dev/ttyACM0";
          ]));
  assert_that (to_run_args with_yuyv)
    (elements_are
       (List.map equal_to
          [
            "--backend";
            "switch";
            "--capture";
            "/dev/video0";
            "--capture-fourcc";
            "YUYV";
            "--serial";
            "/dev/ttyACM0";
          ]));
  let dir = Filename.temp_dir "fourcc_exp_" "" in
  let path = Filename.concat dir "consoles.json" in
  assert_that (save ~path [ with_yuyv ]) (is_ok_and_holds (equal_to ()));
  assert_that
    (expand_console_flag ~path ~env_console_id:None
       [ "--console"; "console-a"; "--runs"; "1" ])
    (is_ok_and_holds
       (elements_are
          (List.map equal_to
             [
               "--backend";
               "switch";
               "--capture";
               "/dev/video0";
               "--capture-fourcc";
               "YUYV";
               "--serial";
               "/dev/ttyACM0";
               "--runs";
               "1";
             ])));
  Sys.remove path;
  Sys.rmdir dir

let () =
  run_test_tt_main
    ("capture_fourcc"
    >::: [
           "decodes valid 4-char ASCII capture_fourcc" >:: test_decode_present;
           "decodes absent and null capture_fourcc as None"
           >:: test_decode_absent_and_null;
           "rejects invalid capture_fourcc values" >:: test_decode_invalid;
           "omits capture_fourcc key when None" >:: test_encode_omits_when_none;
           "round-trips capture_fourcc through save and load"
           >:: test_roundtrip_some;
           "emits --capture-fourcc in to_run_args and expand_console_flag"
           >:: test_run_args_and_expand;
         ])
