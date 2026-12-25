(* The point map folder (Sv_walk.Point_map_files), on small made-up maps written
   to a temporary folder; each refusal changes one thing of a folder that
   reads. *)
open OUnit2
open Matchers
module Files = Sv_walk.Point_map_files

let item ?(more = "") name =
  Printf.sprintf
    {|{"name":%S,"source":"made up","right":1.5,"ahead":-2,"turn":33,"tilt":12.5%s}|}
    name more

let index ?(more = "") items =
  Printf.sprintf {|{"focal":0.65625,"maps":[%s]%s}|} (String.concat "," items)
    more

let bytes n = String.init n (fun i -> Char.chr (i land 0xff))

(* Two points a map; [changed] files replace or join these. *)
let folder ctxt changed =
  let dir = bracket_tmpdir ctxt in
  let write (name, text) =
    Out_channel.with_open_bin (Filename.concat dir name) (fun out ->
        Out_channel.output_string out text)
  in
  List.iter write
    ([
       ("maps.json", index [ item "a"; item "b" ]);
       ("a.points", bytes 24);
       ("a.descriptors", bytes 256);
       ("b.points", bytes 24);
       ("b.descriptors", bytes 256);
     ]
    @ changed);
  dir

let test_a_folder_reads ctxt =
  match Files.read (folder ctxt []) with
  | Error e -> assert_failure e
  | Ok { focal; maps } ->
      let a = List.hd maps in
      assert_that
        (List.map (fun (m : Files.map) -> m.place.name) maps)
        (elements_are [ equal_to "a"; equal_to "b" ]);
      assert_that focal (float_equal 0.65625);
      assert_that a.place.stand
        (equal_to
           ({ player = { x = 1.5; y = -2.; heading = 33. }; tilt = 12.5 }
             : Sv_nav.Point_map_place.stand));
      assert_that
        (a.source, a.points, a.descriptors)
        (equal_to ("made up", bytes 24, bytes 256))

let refused name changed text =
  name >:: fun ctxt ->
  match Files.read (folder ctxt changed) with
  | Ok _ -> assert_failure "read"
  | Error e ->
      assert_bool
        (Printf.sprintf "%S lacks %S" e text)
        (Strings.Contains.substring e text)

let test_no_folder _ =
  assert_bool "read" (Result.is_error (Files.read "no-such-folder"))

let refusals =
  [
    refused "not JSON" [ ("maps.json", "{") ] "maps.json: ";
    refused "no map" [ ("maps.json", index []) ] "names no map";
    refused "a name twice"
      [ ("maps.json", index [ item "a"; item "a" ]) ]
      "names a map twice";
    refused "an unknown field"
      [ ("maps.json", index ~more:{|,"scale":2|} [ item "a" ]) ]
      "scale is not a field";
    refused "a map's unknown field"
      [ ("maps.json", index [ item ~more:{|,"scale":2|} "a" ]) ]
      "maps[0].scale is not a field";
    refused "a map without its files"
      [ ("maps.json", index [ item "c" ]) ]
      "c.points";
    refused "no point" [ ("b.points", ""); ("b.descriptors", "") ] "are no map";
    refused "part of a point" [ ("b.points", bytes 25) ] "are no map";
    refused "another count of descriptors"
      [ ("b.descriptors", bytes 128) ]
      "maps[1].24 bytes of points and 128 of descriptors";
  ]

let () =
  run_test_tt_main
    ("point_map_files"
    >::: ("a folder reads" >:: test_a_folder_reads)
         :: ("no folder" >:: test_no_folder)
         :: refusals)
