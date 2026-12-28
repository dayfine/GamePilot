(* The folder this machine keeps its point maps in
   (Sv_autostory_series.Place_map_dir): one set, or a folder of sets. The sets
   are small made-up ones. *)

open OUnit2
open Matchers
module Dir = Sv_autostory_series.Place_map_dir

let write dir name text =
  Out_channel.with_open_bin (Filename.concat dir name) (fun out ->
      Out_channel.output_string out text)

(* One map of one point. *)
let write_set dir map =
  write dir "maps.json"
    (Printf.sprintf
       {|{"focal": 0.65625, "maps": [{"name": %S, "source": "made up",
          "right": 0, "ahead": 0, "turn": 0, "tilt": 0}]}|}
       map);
  write dir (map ^ ".points") (String.make 12 'p');
  write dir (map ^ ".descriptors") (String.make 128 'd')

let folder_in dir name =
  let made = Filename.concat dir name in
  Sys.mkdir made 0o755;
  made

let map_names (set : Sv_walk_live.Point_map_files.t) =
  List.map
    (fun (m : Sv_walk_live.Point_map_files.map) ->
      m.place.Sv_place.Place_maps.name)
    set.maps

let test_one_set ctxt =
  let dir = bracket_tmpdir ctxt in
  write_set dir "terrace";
  write_set (folder_in dir "older") "lawn";
  assert_that (Dir.read_folder dir)
    (is_ok_and_holds (field (List.map map_names) (equal_to [ [ "terrace" ] ])))

let test_a_folder_of_sets ctxt =
  let dir = bracket_tmpdir ctxt in
  write_set (folder_in dir "b") "lawn";
  write_set (folder_in dir "a") "terrace";
  write (folder_in dir "notes") "notes.txt" "no maps here";
  assert_that (Dir.read_folder dir)
    (is_ok_and_holds
       (field (List.map map_names) (equal_to [ [ "terrace" ]; [ "lawn" ] ])))

let test_a_copy_counts_once ctxt =
  let dir = bracket_tmpdir ctxt in
  write_set (folder_in dir "a") "terrace";
  write_set (folder_in dir "b") "lawn";
  write_set (folder_in dir "c") "terrace";
  assert_that (Dir.read_folder dir)
    (is_ok_and_holds
       (field (List.map map_names) (equal_to [ [ "terrace" ]; [ "lawn" ] ])))

let refused dir words =
  assert_that (Dir.read_folder dir)
    (is_error_and_holds (all_of (List.map contains_substring words)))

let test_no_set ctxt =
  let dir = bracket_tmpdir ctxt in
  refused dir [ dir; "maps.json" ]

let test_a_set_that_does_not_read ctxt =
  let dir = bracket_tmpdir ctxt in
  write_set (folder_in dir "a") "terrace";
  let broken = folder_in dir "b" in
  write broken "maps.json" "{}";
  refused dir [ broken ]

let test_no_such_folder ctxt =
  refused (Filename.concat (bracket_tmpdir ctxt) "gone") [ "gone" ]

let test_the_maps_of_a_checkpoint ctxt =
  let dir = bracket_tmpdir ctxt in
  write_set (folder_in dir "a") "terrace";
  write_set (folder_in dir "b") "lawn";
  match Dir.read_folder dir with
  | Ok ([ terrace; lawn ] as held) ->
      let sets = [ ("20.06", terrace.id); ("20.08", lawn.id) ] in
      let maps held id =
        Option.map map_names (Dir.of_checkpoint ~sets held id)
      in
      assert_that (maps held "20.06") (is_some_and (equal_to [ "terrace" ]));
      assert_that (maps held "20.08") (is_some_and (equal_to [ "lawn" ]));
      assert_that (maps held "20.07") is_none;
      assert_that (maps [ lawn ] "20.07") (is_some_and (equal_to [ "lawn" ]))
  | Ok _ -> assert_failure "not the two sets"
  | Error e -> assert_failure e

let () =
  run_test_tt_main
    ("place map dir"
    >::: [
           "one set" >:: test_one_set;
           "a folder of sets" >:: test_a_folder_of_sets;
           "a copy of a set counts once" >:: test_a_copy_counts_once;
           "no set" >:: test_no_set;
           "a set that does not read" >:: test_a_set_that_does_not_read;
           "the maps of a checkpoint" >:: test_the_maps_of_a_checkpoint;
           "no such folder" >:: test_no_such_folder;
         ])
