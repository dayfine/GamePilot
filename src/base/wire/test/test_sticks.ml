(* The sticks of a press (protocol v1.12): the golden run decodes to the
   commands a program builds, a press without sticks stays a plain press, and
   a tilt outside -1..1 is an error. *)

open OUnit2
open Matchers

let protocol_file name =
  let rec up dir =
    let candidate = Filename.concat dir (Filename.concat "protocol/v1" name) in
    if Sys.file_exists candidate then candidate
    else
      let parent = Filename.dirname dir in
      if parent = dir then assert_failure ("protocol/v1/" ^ name ^ " not found")
      else up parent
  in
  up (Sys.getcwd ())

let decoded = function Ok v -> v | Error e -> assert_failure e

let golden_message name =
  decoded (Wire.message_of_json (Yojson.Safe.from_file (protocol_file name)))

(* The commands of a submit request, none for any other message. *)
let submit_commands = function
  | Wire.Request { call = Wire.Submit { commands; _ }; _ } -> Some commands
  | _ -> None

(* Commands as they go on the wire: the printer for a mismatch, since
   [Wire.command] nests buttons and sticks too deep to re-declare for [show]. *)
let commands_text commands =
  Wire.string_of_message
    (Wire.Request
       {
         id = 0;
         call = Wire.Submit { batch_id = ""; start_at_t_ms = None; commands };
       })

let stick x y =
  match Wire.stick x y with Ok s -> s | Error e -> assert_failure e

let test_golden_run _ =
  let expected =
    [
      Wire.press ~left_stick:(stick 0. 1.) ~hold_ms:1200 ~cooldown_ms:0 [ B ];
      Wire.press ~left_stick:(stick 0.5 0.866) ~hold_ms:400 ~cooldown_ms:0 [ B ];
      Wire.press ~right_stick:(stick (-1.) 0.) ~hold_ms:300 ~cooldown_ms:100 [];
    ]
  in
  assert_that
    (golden_message "44-submit.sticks.request.json")
    (matching ~msg:"the golden run is not a submit of batch run"
       (function
         | Wire.Request
             { call = Wire.Submit { batch_id = "run"; commands; _ }; _ } ->
             Some commands
         | _ -> None)
       (equal_to ~printer:commands_text
          ~msg:"the golden run decodes to other commands" expected))

(* A press without sticks is a v1.11 press: no stick fields on the wire, and
   it decodes back equal (the golden Start press is one). *)
let test_press_without_sticks _ =
  let start = Wire.press ~hold_ms:100 ~cooldown_ms:100 [ Start ] in
  assert_that
    (golden_message "08-submit.request.json")
    (matching ~msg:"the golden Start request is not a submit" submit_commands
       (matching ~msg:"the golden Start submit has no command"
          (function first :: _ -> Some first | [] -> None)
          (equal_to
             ~printer:(fun c -> commands_text [ c ])
             ~msg:"the golden Start press is not Wire.press [Start]" start)));
  let json =
    Wire.json_of_message
      (Wire.Request
         {
           id = 1;
           call =
             Wire.Submit
               { batch_id = "b"; start_at_t_ms = None; commands = [ start ] };
         })
  in
  let text = Yojson.Safe.to_string json in
  List.iter
    (fun f ->
      assert_that text
        (not_
           ~msg:("a press without sticks encodes " ^ f ^ ": " ^ text)
           (contains_substring f)))
    [ "left_stick"; "right_stick" ];
  assert_that
    (decoded (Wire.message_of_json json))
    (matching ~msg:"a press without sticks does not decode to a submit"
       submit_commands
       (equal_to ~printer:commands_text
          ~msg:"a press without sticks does not decode back equal" [ start ]))

let submit_with command =
  Printf.sprintf
    {|{"jsonrpc":"2.0","id":1,"method":"submit","params":{"batch_id":"b","commands":[%s]}}|}
    command

(* [text] does not decode: the error names what is wrong. *)
let is_rejected text =
  match Wire.message_of_string text with
  | Ok _ -> assert_failure ("decoded: " ^ text)
  | Error _ -> ()

let test_rejected_on_the_wire _ =
  List.iter
    (fun command -> is_rejected (submit_with command))
    [
      {|{"press":[],"left_stick":[1.5,0],"hold_ms":1,"cooldown_ms":0}|};
      {|{"press":[],"right_stick":[0,-1.01],"hold_ms":1,"cooldown_ms":0}|};
      {|{"press":[],"left_stick":[0],"hold_ms":1,"cooldown_ms":0}|};
      {|{"press":[],"left_stick":[0,0,0],"hold_ms":1,"cooldown_ms":0}|};
      {|{"press":[],"left_stick":["up",0],"hold_ms":1,"cooldown_ms":0}|};
    ]

let test_out_of_range_sticks _ =
  List.iter
    (fun (x, y) -> assert_that (Wire.stick x y) is_error)
    [ (1.0001, 0.); (0., -2.); (Float.nan, 0.); (0., Float.infinity) ]

let () =
  run_test_tt_main
    ("sticks"
    >::: [
           "golden run" >:: test_golden_run;
           "a press without sticks round-trips without stick fields"
           >:: test_press_without_sticks;
           "out of range sticks are rejected on the wire"
           >:: test_rejected_on_the_wire;
           "out of range sticks are errors" >:: test_out_of_range_sticks;
         ])
