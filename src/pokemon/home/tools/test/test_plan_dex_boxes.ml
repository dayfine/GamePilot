open OUnit2
open Matchers
open Yojson.Safe.Util

let planner = Filename.concat ".." "plan_dex_boxes.exe"

let layout =
  {|{"sections":[
    {"name":"swsh_sv_overlap","boxes":1,"national_dex_numbers":[94,38]},
    {"name":"swsh_only","boxes":1,"national_dex_numbers":[511]},
    {"name":"sv_only","boxes":1,"national_dex_numbers":[744],"milestones":{}}
  ]}|}

let box slots =
  `List (slots @ List.init (30 - List.length slots) (fun _ -> `Null))

let inventory source =
  `Assoc
    [ ("241", box source); ("261", box []); ("262", box []); ("263", box []) ]

let copy national form games =
  `Assoc
    [
      ("national_dex", `Int national);
      ("form", `String form);
      ("games", `List (List.map (fun game -> `String game) games));
    ]

let audited ?review ?(violet_blocked = false) national =
  let fields =
    [
      ("national_dex", `Int national);
      ("violet_blocked", `Bool violet_blocked);
      ("multiple_forms", `Bool true);
    ]
  in
  `Assoc
    (fields
    @ Option.to_list (Option.map (fun value -> ("review", value)) review))

let with_file contents f =
  let path = Filename.temp_file "home_planner_" ".json" in
  Fun.protect
    ~finally:(fun () -> Sys.remove path)
    (fun () ->
      Out_channel.with_open_bin path (fun ch -> output_string ch contents);
      f path)

let run_process args output errors =
  let flags = [ Unix.O_WRONLY; Unix.O_TRUNC; Unix.O_CLOEXEC ] in
  let with_output path f =
    let fd = Unix.openfile path flags 0 in
    Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> f fd)
  in
  let pid =
    with_output output (fun stdout ->
        with_output errors (fun stderr ->
            Unix.create_process planner args Unix.stdin stdout stderr))
  in
  snd (Unix.waitpid [] pid)

let run ?(options = []) inventory =
  with_file layout (fun layout_path ->
      with_file (Yojson.Safe.to_string inventory) (fun inventory_path ->
          with_file "" (fun output ->
              with_file "" (fun errors ->
                  let args =
                    [
                      planner;
                      inventory_path;
                      "--layout";
                      layout_path;
                      "--destination-start";
                      "261";
                    ]
                    @ options
                  in
                  let status = run_process (Array.of_list args) output errors in
                  ( status,
                    In_channel.with_open_bin output In_channel.input_all,
                    In_channel.with_open_bin errors In_channel.input_all )))))

let json_result expected (status, output, errors) =
  assert_that status (equal_to ~msg:errors (Unix.WEXITED expected));
  Yojson.Safe.from_string output

let moves input = run input |> json_result 0 |> member "moves" |> to_list

let source move =
  let source = member "source" move in
  ( member "slot" source |> to_int,
    member "pokemon" source |> member "form" |> to_string )

let standard_gengar = copy 94 "standard" [ "sv"; "swsh" ]
let kantonian_ninetales = copy 38 "kantonian" [ "sv"; "swsh" ]

let reviewed_forms _ =
  let alolan = copy 38 "alolan" [ "sv" ] in
  let input =
    inventory
      [
        audited 94;
        audited ~review:standard_gengar 94;
        audited ~review:alolan 38;
        audited ~review:kantonian_ninetales 38;
      ]
  in
  assert_that
    (List.map source (moves input))
    (equal_to [ (2, "standard"); (4, "kantonian") ])

let unreviewed _ = assert_that (moves (inventory [ audited 94 ])) (equal_to [])

let violet_block _ =
  let swsh_only = copy 511 "standard" [ "swsh" ] in
  let input =
    inventory
      [
        audited ~violet_blocked:true ~review:standard_gengar 94;
        audited ~violet_blocked:true ~review:swsh_only 511;
      ]
  in
  assert_that (List.map source (moves input)) (equal_to [ (2, "standard") ])

let mismatched_review _ =
  let status, _, errors =
    run (inventory [ audited ~review:standard_gengar 38 ])
  in
  assert_that status (equal_to (Unix.WEXITED 2));
  assert_that (String.trim errors)
    (equal_to
       "plan_dex_boxes: HOME box 241, slot 1: reviewed National Dex number \
        differs from source audit")

let verification _ =
  let input = inventory [ audited ~review:standard_gengar 94 ] in
  let verify expected occupant =
    let after = `Assoc [ ("241", box []); ("261", box [ occupant ]) ] in
    with_file (Yojson.Safe.to_string after) (fun path ->
        run ~options:[ "--verify-after"; path ] input
        |> json_result expected |> member "verification")
  in
  let correct = verify 0 standard_gengar in
  let wrong = verify 1 (copy 94 "mega" [ "sv"; "swsh" ]) in
  assert_that (member "passed" correct |> to_bool) (equal_to true);
  assert_that (member "passed" wrong |> to_bool) (equal_to false)

let () =
  run_test_tt_main
    ("HOME source audit"
    >::: [
           "choose the eligible reviewed forms" >:: reviewed_forms;
           "skip an unreviewed source" >:: unreviewed;
           "apply the Violet block per copy" >:: violet_block;
           "reject a stale review" >:: mismatched_review;
           "verify the exact moved form" >:: verification;
         ])
