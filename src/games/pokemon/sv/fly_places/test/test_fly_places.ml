(* SV's fly places table and the routes between its places: the table loads,
   each region's anchor is one of its places, the two flights measured on the
   console come back within rounding (Area Zero to the Academy after a switch
   to Paldea, Cortondo Gym to the Academy), the vector math on made-up points,
   and the errors for a malformed table or an unmeasured place. *)

open OUnit2
open Matchers
module Table = Sv_fly_places.Fly_place_table
module Route = Sv_rules.Fly_route

let table = Result.get_ok (Table.load ())
let round2 v = Float.round (v *. 100.) /. 100.

let rounded (r : Route.t) =
  let x, y = r.stick in
  (r.switch_to, (round2 x, round2 y), r.hold_ms)

let show (switch_to, (x, y), hold_ms) =
  Printf.sprintf "%s (%.2f, %.2f) %dms"
    (Option.fold ~none:"same map" ~some:Route.region_name switch_to)
    x y hold_ms

let route_is ~from ~to_ want _ =
  assert_that
    (Result.map rounded (Table.route table ~from ~to_))
    (is_ok_and_holds (equal_to ~printer:show want))

let refused ~from ~to_ message _ =
  assert_that
    (Table.route table ~from ~to_)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let place name region at : Route.place = { name; region; at }

let vector_math _ =
  let a = place "a" Paldea (Some { x = 0.; y = 0. }) in
  let b = place "b" Paldea (Some { x = 300.; y = -400. }) in
  assert_that
    (Result.map rounded (Route.plan ~from:a ~to_:b ~anchor:None))
    (is_ok_and_holds (equal_to ~printer:show (None, (0.6, -0.8), 500)))

let switch_starts_at_anchor _ =
  let far = place "far" Kitakami None in
  let anchor = place "anchor" Paldea (Some { x = 10.; y = 10. }) in
  let b = place "b" Paldea (Some { x = 10.; y = 30. }) in
  assert_that
    (Result.map rounded (Route.plan ~from:far ~to_:b ~anchor:(Some anchor)))
    (is_ok_and_holds (equal_to ~printer:show (Some Route.Paldea, (0., 1.), 20)))

let to_the_anchor_holds_nothing _ =
  let far = place "far" Blueberry None in
  let anchor = place "anchor" Paldea (Some { x = 10.; y = 10. }) in
  assert_that
    (Result.map rounded
       (Route.plan ~from:far ~to_:anchor ~anchor:(Some anchor)))
    (is_ok_and_holds (equal_to ~printer:show (Some Route.Paldea, (0., 0.), 0)))

let anchors_are_places _ =
  List.iter
    (fun name ->
      assert_that (Result.is_ok (Table.find table name)) (equal_to true))
    [ "area_zero"; "crystal_pool" ]

let parse text = Table.parse ~source:"t.json" (Yojson.Safe.from_string text)

let parse_refused text message _ =
  assert_that
    (Result.map ignore (parse text))
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let header = {|"format": "gamepilot-sv-fly-places/1", "game": "sv"|}

let () =
  run_test_tt_main
    ("SV fly places"
    >::: [
           ( "the table loads with its places" >:: fun _ ->
             assert_that (List.length (Table.places table) >= 6) (equal_to true)
           );
           "each region's anchor is a place" >:: anchors_are_places;
           "Cortondo Gym to the Academy, as 02.10 measured it"
           >:: route_is ~from:"cortondo_gym" ~to_:"naranja_uva_academy"
                 (None, (0.98, 0.2), 1605);
           "Mossui Town to the Academy: Paldea's map from Area Zero, as 02.13 \
            measured it"
           >:: route_is ~from:"mossui_town" ~to_:"naranja_uva_academy"
                 (Some Paldea, (-0.16, -0.99), 1075);
           "the Blueberry bridge to the Academy: one switch to Paldea"
           >:: route_is ~from:"blueberry_academy" ~to_:"naranja_uva_academy"
                 (Some Paldea, (-0.16, -0.99), 1075);
           "the unit stick and the distance" >:: vector_math;
           "after a switch the fly starts at the anchor"
           >:: switch_starts_at_anchor;
           "a fly to the anchor itself holds the stick for nothing"
           >:: to_the_anchor_holds_nothing;
           "an unknown place suggests the nearest"
           >:: refused ~from:"cortondo_gym" ~to_:"area_zer"
                 "no fly place \"area_zer\"; did you mean area_zero?";
           "a place with no point, within its region"
           >:: refused ~from:"mossui_town" ~to_:"crystal_pool"
                 "mossui_town has no measured map point.";
           "a region with no anchor"
           >:: refused ~from:"cortondo_gym" ~to_:"blueberry_academy"
                 "blueberry has no anchor to fly from after a map switch.";
           "an unknown region"
           >:: parse_refused
                 ({|{|} ^ header
                ^ {|, "places": {"x": {"region": "galar", "at": [0, 0]}}}|})
                 "t.json: places.x.unknown region \"galar\" (expected paldea, \
                  kitakami or blueberry).";
           "an anchor that is not a place"
           >:: parse_refused
                 ({|{|} ^ header ^ {|, "regions": {"paldea": {"anchor": "y"}}}|})
                 "t.json: regions.paldea.anchor \"y\" is not a place.";
           "another format"
           >:: parse_refused {|{"format": "x/1"}|}
                 "t.json: format is \"x/1\", not \"gamepilot-sv-fly-places/1\".";
         ])
