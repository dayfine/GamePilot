(* A section's described route (Described_route_decode): two small files made up
   here decode to typed legs, and each thing the format refuses, put into them
   one at a time, is refused with an error that names it. *)

open OUnit2
open Matchers
open Sv_rules.Described_route

let first_leg =
  {|{"leg": "to the river", "note": "past the boulder",
     "go": {"heading_deg": [70, -35.5]},
     "shows": {"surface": "grass", "at_least": 0.5},
     "until": {"surface": "grass", "at_most": 0.2}}|}

let turning_leg =
  {|{"leg": "round the bend", "go": {"heading_deg": [-180]},
     "shows": {"surface": "grass", "at_most": 1},
     "until": {"heading_deg": 180}}|}

let last_leg =
  {|{"leg": "to the huts", "go": {"heading_deg": [0]},
     "shows": {"landmark": "huts"}, "until": {"sight": "dialog"}}|}

let route_of ?(section = "a-to-b") legs =
  Printf.sprintf {|{"route": "A to B", "section": "%s", "legs": [%s]}|} section
    (String.concat ", " legs)

let huts =
  {|{"landmark": "huts", "looks": "white huts", "read_by": "hut finder",
     "on_legs": ["to the huts"]}|}

let dialog =
  {|{"sight": "dialog", "looks": "a text box", "read_by": "dialog reader"}|}

let landmarks_of ?(huts = huts) ?(dialog = dialog) () =
  Printf.sprintf {|{"section": "a-to-b", "landmarks": [%s], "sights": [%s]}|}
    huts dialog

let decode ?(landmarks = landmarks_of ()) route =
  Sv_plan_format.Described_route_decode.section
    ~route:(Yojson.Safe.from_string route)
    ~landmarks:(Yojson.Safe.from_string landmarks)

let good = route_of [ first_leg; turning_leg; last_leg ]
let show_error = function Ok () -> "Ok" | Error e -> "Error " ^ e

let decodes _ =
  assert_that
    (Result.map (fun ((route : route), _) -> route.legs) (decode good))
    (equal_to
       (Ok
          [
            {
              name = "to the river";
              note = Some "past the boulder";
              headings_deg = [ 70.; -35.5 ];
              shows = Shows_grass (At_least 0.5);
              until = Until_grass (At_most 0.2);
            };
            {
              name = "round the bend";
              note = None;
              headings_deg = [ -180. ];
              shows = Shows_grass (At_most 1.);
              until = Until_heading 180.;
            };
            {
              name = "to the huts";
              note = None;
              headings_deg = [ 0. ];
              shows = Shows_landmark "huts";
              until = Until_sight "dialog";
            };
          ]))

let decodes_landmarks _ =
  assert_that
    (Result.map snd (decode good))
    (equal_to
       (Ok
          {
            section = "a-to-b";
            landmarks =
              [
                {
                  name = "huts";
                  looks = "white huts";
                  read_by = Some "hut finder";
                  on_legs = [ "to the huts" ];
                };
              ];
            sights =
              [
                {
                  name = "dialog";
                  looks = "a text box";
                  read_by = Some "dialog reader";
                };
              ];
          }))

let refused ?landmarks route error _ =
  assert_that
    (Result.map ignore (decode ?landmarks route))
    (equal_to ~printer:show_error (Error error))

(* A route of one leg, whose parts are given or good. *)
let one ?(go = {|{"heading_deg": [0]}|})
    ?(shows = {|{"surface": "grass", "at_least": 0.5}|})
    ?(until = {|{"heading_deg": 0}|}) ?(more = "") () =
  route_of
    [
      Printf.sprintf
        {|{"leg": "to the huts", "go": %s, "shows": %s, "until": %s%s}|} go
        shows until more;
    ]

let heading_error n =
  "route.json: legs[0].go." ^ n ^ " must be a number from -180 to 180."

let no_headings =
  "route.json: legs[0].go.heading_deg must be a list of one or more headings."

let route_refusals =
  [
    ( "an unknown field of the route",
      {|{"route": "A to B", "section": "a-to-b", "legs": [], "room": 1}|},
      "route.json: room is not a known field." );
    ( "an unknown field of a leg",
      one ~more:{|, "pass": []|} (),
      "route.json: legs[0].pass is not a known field." );
    ( "an unknown field of go",
      one ~go:{|{"heading_deg": [0], "bends": "left"}|} (),
      "route.json: legs[0].go.bends is not a known field." );
    ( "an unknown field of a surface",
      one ~shows:{|{"surface": "grass", "at_least": 0.5, "for_s": 1}|} (),
      "route.json: legs[0].shows.for_s is not a known field." );
    ( "a second kind of end",
      one ~until:{|{"heading_deg": 0, "sight": "dialog"}|} (),
      "route.json: legs[0].until.sight is not a known field." );
    ("no legs", route_of [], "route.json: legs must not be empty.");
    ("no headings", one ~go:{|{"heading_deg": []}|} (), no_headings);
    ("a heading outside a list", one ~go:{|{"heading_deg": 30}|} (), no_headings);
    ( "a heading over 180",
      one ~go:{|{"heading_deg": [0, 180.5]}|} (),
      heading_error "heading_deg[1]" );
    ( "a heading under -180",
      one ~go:{|{"heading_deg": [-181]}|} (),
      heading_error "heading_deg[0]" );
    ( "an end's heading over 180",
      one ~until:{|{"heading_deg": 181}|} (),
      "route.json: legs[0].until.heading_deg must be a number from -180 to 180."
    );
    ( "no shows",
      route_of
        [
          {|{"leg": "to the huts", "go": {"heading_deg": [0]},
             "until": {"heading_deg": 0}}|};
        ],
      "route.json: legs[0].shows is missing." );
    ( "no until",
      route_of
        [
          {|{"leg": "to the huts", "go": {"heading_deg": [0]},
             "shows": {"landmark": "huts"}}|};
        ],
      "route.json: legs[0].until is missing." );
    ( "a share over 1",
      one ~shows:{|{"surface": "grass", "at_least": 1.1}|} (),
      "route.json: legs[0].shows.at_least must be a number from 0 to 1." );
    ( "a share under 0",
      one ~until:{|{"surface": "grass", "at_most": -0.1}|} (),
      "route.json: legs[0].until.at_most must be a number from 0 to 1." );
    ( "a surface without a share",
      one ~shows:{|{"surface": "grass"}|} (),
      "route.json: legs[0].shows.surface needs one of at_least and at_most." );
    ( "a surface nothing reads",
      one ~until:{|{"surface": "rock_trail", "at_least": 0.5}|} (),
      "route.json: legs[0].until.surface: nothing reads \"rock_trail\", only \
       grass." );
    ( "a landmark that is not described",
      one ~shows:{|{"landmark": "tower"}|} (),
      "route.json: leg \"to the huts\": the landmark \"tower\" is not \
       described." );
    ( "a sight that is not described",
      one ~until:{|{"sight": "fade"}|} (),
      "route.json: leg \"to the huts\": the sight \"fade\" is not described." );
    ( "another section's landmarks",
      route_of ~section:"b-to-c" [ last_leg ],
      "route.json: the route is of section \"b-to-c\", the landmarks of \
       \"a-to-b\"." );
  ]

let unread_huts read_by =
  landmarks_of
    ~huts:
      (Printf.sprintf
         {|{"landmark": "huts", "looks": "white huts",%s
            "on_legs": ["to the huts"]}|}
         read_by)
    ()

let landmark_refusals =
  [
    ( "a landmark nothing reads",
      unread_huts "",
      "route.json: leg \"to the huts\": nothing reads the landmark \"huts\"." );
    ( "a landmark with an empty reader",
      unread_huts {| "read_by": " ",|},
      "route.json: leg \"to the huts\": nothing reads the landmark \"huts\"." );
    ( "a sight nothing reads",
      landmarks_of ~dialog:{|{"sight": "dialog", "looks": "a text box"}|} (),
      "route.json: leg \"to the huts\": nothing reads the sight \"dialog\"." );
    ( "a landmark on a leg that is not there",
      landmarks_of
        ~huts:
          {|{"landmark": "huts", "looks": "white huts", "read_by": "hut finder",
             "on_legs": ["to the tower"]}|}
        (),
      "route.json: landmark \"huts\": the route has no leg \"to the tower\"." );
    ( "an unknown field of a landmark",
      unread_huts {| "at": [1, 2],|},
      "landmarks.json: landmarks[0].at is not a known field." );
    ( "an unknown field of a sight",
      landmarks_of
        ~dialog:{|{"sight": "dialog", "looks": "a text box", "for_s": 1}|} (),
      "landmarks.json: sights[0].for_s is not a known field." );
    ( "an unknown field of the landmarks file",
      {|{"section": "a-to-b", "rocks": []}|},
      "landmarks.json: rocks is not a known field." );
  ]

let suite =
  "described_route"
  >::: [
         "a route decodes" >:: decodes;
         "its landmarks decode" >:: decodes_landmarks;
       ]
       @ List.map
           (fun (name, route, error) ->
             "refuses " ^ name >:: refused route error)
           route_refusals
       @ List.map
           (fun (name, landmarks, error) ->
             "refuses " ^ name >:: refused ~landmarks good error)
           landmark_refusals

let () = run_test_tt_main suite
