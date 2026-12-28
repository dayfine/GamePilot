(* The point map folder (Sv_walk_live.Point_map_files), on small made-up maps written
   to a temporary folder; each refusal changes one thing of a folder that
   reads. *)
open OUnit2
open Matchers
module Files = Sv_walk_live.Point_map_files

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

let place name : Sv_place.Place_maps.map =
  let player : Sv_motion.Goal_walk.pose = { x = 1.5; y = -2.; heading = 33. } in
  { name; stand = { player; tilt = 12.5 } }

let map name : Files.map =
  {
    place = place name;
    source = "made up";
    points = bytes 24;
    descriptors = bytes 256;
  }

let test_a_folder_reads ctxt =
  assert_that
    (Files.read (folder ctxt []))
    (is_ok_and_holds
       (all_of
          [
            field (fun (f : Files.t) -> f.focal) (equal_to 0.65625);
            field (fun (f : Files.t) -> f.maps) (equal_to [ map "a"; map "b" ]);
            field
              (fun (f : Files.t) -> f.id)
              (equal_to "5260fc0d5b7c3f38d1a093582f173647");
          ]))

let id ctxt changed =
  match Files.read (folder ctxt changed) with
  | Ok files -> files.id
  | Error e -> assert_failure e

(* The same bytes elsewhere are the same set; one byte or the order is not. *)
let test_the_id_is_of_the_bytes ctxt =
  let another = not_ (equal_to (id ctxt [])) in
  assert_that (id ctxt []) (equal_to (id ctxt []));
  assert_that (id ctxt [ ("a.descriptors", String.make 256 'x') ]) another;
  assert_that (id ctxt [ ("maps.json", index [ item "b"; item "a" ]) ]) another

let refused name changed text =
  name >:: fun ctxt ->
  assert_that
    (Files.read (folder ctxt changed))
    (is_error_and_holds (contains_substring text))

let test_no_folder _ =
  assert_that
    (Files.read "no-such-folder")
    (is_error_and_holds (contains_substring "no-such-folder"))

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
         :: ("the id is of the bytes" >:: test_the_id_is_of_the_bytes)
         :: ("no folder" >:: test_no_folder)
         :: refusals)
