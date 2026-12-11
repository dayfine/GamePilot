(* SV's fly places table and the routes between its places: the table loads,
   each region's anchor is one of its places, the flights measured on the
   console come back as their pulses (Area Zero to the Academy after a switch
   to Paldea, Cortondo Gym to the Academy, the Academy to Mesagoza East), the
   pulse math on made-up points, a route's text, and the errors for a malformed table or an
   unmeasured place. *)

open OUnit2
open Matchers
module Table = Sv_fly_places.Fly_place_table
module Route = Sv_rules.Fly_route

let table = Result.get_ok (Table.load ())

let route_is ~from ~to_ want _ =
  assert_that
    (Table.route table ~from ~to_)
    (is_ok_and_holds (equal_to ~printer:Route.to_string want))

let refused ~from ~to_ message _ =
  assert_that
    (Table.route table ~from ~to_)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let place name region at : Route.place =
  { name; region; at; flypoint = Pokecenter }

let pulse (x, y) hold_ms : Route.pulse = { stick = (x, y); hold_ms }

(* [count] equal pulses at [stick] for [hold_ms] each. *)
let pulses count stick hold_ms = List.init count (fun _ -> pulse stick hold_ms)

let route ?switch_to ?(snap_to = Route.Pokecenter) east_px north_px pulses :
    Route.t =
  { switch_to; east_px; north_px; pulses; snap_to }

let to_area_zero_academy =
  route ~switch_to:Paldea (-52.) (-321.)
    (pulse (-1., 0.) 167 :: pulses 3 (0., -1.) 370)

let pulses_of ~from ~to_ ~anchor =
  Result.map (fun (r : Route.t) -> r.pulses) (Route.plan ~from ~to_ ~anchor)

let pulses_are want got =
  assert_that got
    (is_ok_and_holds
       (equal_to
          ~printer:(fun ps ->
            String.concat "; "
              (List.map
                 (fun ({ stick = x, y; hold_ms } : Route.pulse) ->
                   Printf.sprintf "(%.0f, %.0f) %d" x y hold_ms)
                 ps))
          want))

(* 300 px east: 3 pulses of 100 px, 344 ms each; 40 px south: one of 122
   ms. *)
let pulse_math _ =
  let a = place "a" Paldea (Some { x = 0.; y = 0. }) in
  let b = place "b" Paldea (Some { x = 300.; y = -40. }) in
  pulses_are
    (List.init 3 (fun _ -> pulse (1., 0.) 344) @ [ pulse (0., -1.) 122 ])
    (pulses_of ~from:a ~to_:b ~anchor:None)

(* 12.01's fly from Glaseado Gym to West Province (Area One) Central, 1073 px
   west and 937 px south: 9 pulses of 416 ms and 8 of 408 ms, where pulses of
   at most 150 ms took 43. *)
let long_move _ =
  assert_that
    (Route.pulses ~east_px:(-1073.) ~north_px:(-937.))
    (equal_to
       ~printer:(fun ps -> string_of_int (List.length ps) ^ " pulses")
       (pulses 9 (-1., 0.) 416 @ pulses 8 (0., -1.) 408))

(* A move under 3 px on an axis holds nothing on it; a short one holds at
   least 10 ms. *)
let short_moves _ =
  let a = place "a" Paldea (Some { x = 0.; y = 0. }) in
  let b = place "b" Paldea (Some { x = -2.; y = 5. }) in
  pulses_are [ pulse (0., 1.) 10 ] (pulses_of ~from:a ~to_:b ~anchor:None)

let switch_starts_at_anchor _ =
  let far = place "far" Kitakami None in
  let anchor = place "anchor" Paldea (Some { x = 10.; y = 10. }) in
  let b = place "b" Paldea (Some { x = 10.; y = 30. }) in
  assert_that
    (Route.plan ~from:far ~to_:b ~anchor:(Some anchor))
    (is_ok_and_holds
       (equal_to ~printer:Route.to_string
          (route ~switch_to:Paldea 0. 20. [ pulse (0., 1.) 48 ])))

let text _ =
  assert_that
    (Route.to_string to_area_zero_academy)
    (equal_to ~printer:Fun.id
       "map paldea, cursor -52 px east, -321 px north (1 x 167 ms west, 3 x \
        370 ms south)")

let to_the_anchor_holds_nothing _ =
  let far = place "far" Blueberry None in
  let anchor = place "anchor" Paldea (Some { x = 10.; y = 10. }) in
  pulses_are [] (pulses_of ~from:far ~to_:anchor ~anchor:(Some anchor))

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

let header = {|"format": "gamepilot-sv-fly-places/2", "game": "sv"|}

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
                 (route 477. 97.
                    (pulses 4 (1., 0.) 416 @ [ pulse (0., 1.) 333 ]));
           "Mossui Town to the Academy: Paldea's map from Area Zero, as 02.13 \
            measured it"
           >:: route_is ~from:"mossui_town" ~to_:"naranja_uva_academy"
                 to_area_zero_academy;
           "the Blueberry bridge to the Academy: one switch to Paldea"
           >:: route_is ~from:"blueberry_academy" ~to_:"naranja_uva_academy"
                 to_area_zero_academy;
           "the Academy to Mesagoza East, its icon's offset on the map"
           >:: route_is ~from:"naranja_uva_academy"
                 ~to_:"mesagoza_east_pokecenter"
                 (route 137. (-16.)
                    (pulses 2 (1., 0.) 228 @ [ pulse (0., -1.) 33 ]));
           "a route's text: its map, move and pulses" >:: text;
           "equal pulses of at most 460 ms, x then y" >:: pulse_math;
           "12.01's long move: 17 pulses, not 43" >:: long_move;
           "a short move: none under 3 px, 10 ms at least" >:: short_moves;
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
           "an unknown flypoint"
           >:: parse_refused
                 ({|{|} ^ header
                ^ {|, "places": {"x": {"region": "paldea", "flypoint": "gym"}}}|}
                 )
                 "t.json: places.x.unknown flypoint \"gym\" (expected \
                  pokecenter or fast_travel).";
           ( "the watchtower is a fast-travel place" >:: fun _ ->
             assert_that
               (Result.map
                  (fun (p : Route.place) -> p.flypoint)
                  (Table.find table "area_three_watchtower"))
               (is_ok_and_holds (equal_to Route.Fast_travel)) );
           "an anchor that is not a place"
           >:: parse_refused
                 ({|{|} ^ header ^ {|, "regions": {"paldea": {"anchor": "y"}}}|})
                 "t.json: regions.paldea.anchor \"y\" is not a place.";
           "another format"
           >:: parse_refused {|{"format": "x/1"}|}
                 "t.json: format is \"x/1\", not \"gamepilot-sv-fly-places/2\".";
         ])
