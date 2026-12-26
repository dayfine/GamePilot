(* A route's file (Sv_walk.Place_route_file): small made-up ones written to a
   temporary folder, each refusal one thing changed of a file that reads; then
   the program's own files, whose first sticks must keep clear of what the file
   says stands there. *)
open OUnit2
open Matchers
module File = Sv_walk.Place_route_file
module Way = Sv_walk.Place_way
module Room = Sv_nav.Ground_room
module Route = Sv_rules.Goal_route

let from = {|{"right": 1, "ahead": -2.5, "heading": 70}|}
let places = {|[{"right": 3, "ahead": 4}, {"right": 3, "ahead": 9}]|}
let ground = {|[{"id": "a", "kind": "rock", "points": [[6, 0], [7, 0]]}]|}

let file ?(from = from) ?(places = places) ?(ground = ground) ?(unplaced = "25")
    ?(more = "") () =
  Printf.sprintf
    {|{"from": %s, "places": %s, "ground": %s, "unplaced_s": %s%s}|} from places
    ground unplaced more

let read ctxt text =
  let path = Filename.concat (bracket_tmpdir ctxt) "places.json" in
  Out_channel.with_open_bin path (fun out -> Out_channel.output_string out text);
  File.read path

let point x y : Route.point = { x; y }

let test_a_route_reads ctxt =
  assert_that
    (read ctxt (file ()))
    (is_ok_and_holds
       (all_of
          [
            field
              (fun (r : Way.route) -> r.from)
              (equal_to
                 ({ x = 1.; y = -2.5; heading = 70. } : Sv_nav.Goal_walk.pose));
            field
              (fun (r : Way.route) -> r.places)
              (equal_to [ point 3. 4.; point 3. 9. ]);
            field (fun (r : Way.route) -> r.unplaced_ms) (float_equal 25_000.);
            field
              (fun (r : Way.route) -> Room.at r.ground (point 6.5 2.))
              (float_equal 2.);
          ]))

let refused name text why =
  name >:: fun ctxt ->
  assert_that (read ctxt text) (is_error_and_holds (contains_substring why))

let refusals =
  [
    refused "not JSON" "{" "places.json";
    refused "an unknown field"
      (file ~more:{|, "map": 2|} ())
      "map is not a field";
    refused "a start with no heading"
      (file ~from:{|{"right": 1, "ahead": 2}|} ())
      "from.heading";
    refused "no place" (file ~places:"[]" ()) "places names no place";
    refused "a place that is no number"
      (file ~places:{|[{"right": "3", "ahead": 4}]|} ())
      "places[0].right is not a number";
    refused "another kind"
      (file ~ground:{|[{"id": "a", "kind": "tree", "points": [[6, 0]]}]|} ())
      "ground[0].kind is";
    refused "a rock of one point"
      (file ~ground:{|[{"id": "a", "kind": "rock", "points": [[6, 0]]}]|} ())
      "ground[0].points are two at least";
  ]

let test_no_file _ =
  assert_that
    (File.read "no-such-folder/places.json")
    (is_error_and_holds (contains_substring "no-such-folder/places.json"))

(* Every route folder of the program that has a file of places. *)
let routes = "../../../programs/autostory/routes"

let route_files =
  Array.to_list (Sys.readdir routes)
  |> List.map (fun name -> String.concat "/" [ routes; name; "places.json" ])
  |> List.filter Sys.file_exists

let test_its_opening_keeps_clear path _ =
  assert_that (File.read path)
    (is_ok_and_holds
       (field
          (fun (r : Way.route) ->
            Room.along r.ground ~before:(0., 0.) r.from (Way.opening r))
          (gt (module Float_ord) Room.touches)))

let suite =
  "place route file"
  >::: [
         "a route reads" >:: test_a_route_reads;
         "no file" >:: test_no_file;
         "refusals" >::: refusals;
         "the program's routes"
         >::: List.map
                (fun path -> path >:: test_its_opening_keeps_clear path)
                route_files;
       ]

let () = run_test_tt_main suite
