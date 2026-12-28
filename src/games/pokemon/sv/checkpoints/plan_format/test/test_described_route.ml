(* A route's walk as described (Described_route_decode): a small one made up here
   decodes to typed legs, and each thing the format refuses, put into it one at
   a time, is refused with an error that names it. *)

open OUnit2
open Matchers
open Sv_rules.Described_route

let first_leg =
  {|{"leg": "to the river", "note": "past the boulder",
     "go": {"heading_deg": [70, -35.5]}, "keep": "left", "slope": "down",
     "drop": ["left", "right"], "confirm": ["tree"],
     "until": {"ground": "bare"}}|}

let turning_leg =
  {|{"leg": "round the bend", "go": {"heading_deg": [-180]}, "keep": "right",
     "slope": "up", "drop": [], "until": {"heading_deg": 180}}|}

let lawn_leg =
  {|{"leg": "over the lawn", "go": {"heading_deg": [0]},
     "until": {"landmark": "huts"}}|}

let last_leg =
  {|{"leg": "to the huts", "go": {"heading_deg": [0]},
     "until": {"sight": "dialog"}}|}

let route_of legs = Printf.sprintf {|"legs": [%s]|} (String.concat ", " legs)

let huts =
  {|{"landmark": "huts", "looks": "white huts", "read_by": "hut finder"}|}

let tree = {|{"landmark": "tree", "looks": "a tree by a beam of light"}|}

let dialog =
  {|{"sight": "dialog", "looks": "a text box", "read_by": "dialog reader"}|}

let landmarks_of ?(landmarks = [ huts; tree ]) ?(sights = [ dialog ]) () =
  Printf.sprintf {|"landmarks": [%s], "sights": [%s]|}
    (String.concat ", " landmarks)
    (String.concat ", " sights)

let decode ?(landmarks = landmarks_of ()) route =
  Printf.sprintf {|{"described": {%s, %s}}|} route landmarks
  |> Yojson.Safe.from_string |> Yojson.Safe.Util.to_assoc
  |> Sv_plan_format.Described_route_decode.described ~where:"f: "

let good = route_of [ first_leg; turning_leg; lawn_leg; last_leg ]
let show_error = function Ok () -> "Ok" | Error e -> "Error " ^ e

let plain name =
  {
    name;
    note = None;
    headings_deg = [ 0. ];
    keep = None;
    slope = None;
    drop = [];
    confirm = [];
    until = Until_ground Grass;
  }

let decodes _ =
  assert_that
    (Result.map (fun described -> described.legs) (decode good))
    (equal_to
       (Ok
          [
            {
              name = "to the river";
              note = Some "past the boulder";
              headings_deg = [ 70.; -35.5 ];
              keep = Some Left;
              slope = Some Down;
              drop = [ Left; Right ];
              confirm = [ "tree" ];
              until = Until_ground Bare;
            };
            {
              (plain "round the bend") with
              headings_deg = [ -180. ];
              keep = Some Right;
              slope = Some Up;
              until = Until_heading 180.;
            };
            { (plain "over the lawn") with until = Until_landmark "huts" };
            { (plain "to the huts") with until = Until_sight "dialog" };
          ]))

let decodes_landmarks _ =
  assert_that
    (Result.map
       (fun { landmarks; sights; _ } -> (landmarks, sights))
       (decode good))
    (equal_to
       (Ok
          ( [
              {
                name = "huts";
                looks = "white huts";
                read_by = Some "hut finder";
              };
              {
                name = "tree";
                looks = "a tree by a beam of light";
                read_by = None;
              };
            ],
            [
              {
                name = "dialog";
                looks = "a text box";
                read_by = Some "dialog reader";
              };
            ] )))

(* Each kind is looked up on its own, so a name may be used once in each. *)
let takes landmarks _ =
  assert_that
    (Result.map ignore (decode ~landmarks good))
    (equal_to ~printer:show_error (Ok ()))

let refused ?landmarks route error _ =
  assert_that
    (Result.map ignore (decode ?landmarks route))
    (equal_to ~printer:show_error (Error error))

(* A route of one leg, whose parts are given or good. *)
let one ?(go = {|{"heading_deg": [0]}|}) ?(until = {|{"heading_deg": 0}|})
    ?(more = {|"confirm": ["huts", "tree"]|}) () =
  route_of
    [
      Printf.sprintf {|{"leg": "to the huts", "go": %s, "until": %s, %s}|} go
        until more;
    ]

let heading_error n =
  "f: described.legs[0].go." ^ n ^ " must be a number from -180 to 180."

let no_headings =
  "f: described.legs[0].go.heading_deg must be a list of one or more headings."

let without key =
  let is_kept (name, _) = name <> key in
  {|{|} ^ good ^ ", " ^ landmarks_of () ^ "}"
  |> Yojson.Safe.from_string |> Yojson.Safe.Util.to_assoc |> List.filter is_kept
  |> fun fields ->
  Sv_plan_format.Described_route_decode.described ~where:"f: "
    [ ("described", `Assoc fields) ]

let needs key =
  "refuses no " ^ key >:: fun _ ->
  assert_that
    (Result.map ignore (without key))
    (equal_to ~printer:show_error
       (Error (Printf.sprintf "f: described.%s is missing." key)))

let one_end =
  "f: described.legs[0].until must have one of ground, heading_deg, landmark \
   and sight."

let route_refusals =
  [
    ( "an unknown field",
      good ^ {|, "room": 1|},
      "f: described.room is not a known field." );
    ( "an unknown field of a leg",
      one ~more:{|"shows": {"landmark": "huts"}|} (),
      "f: described.legs[0].shows is not a known field." );
    ( "an unknown field of go",
      one ~go:{|{"heading_deg": [0], "bends": "left"}|} (),
      "f: described.legs[0].go.bends is not a known field." );
    ( "a second kind of end",
      one ~until:{|{"heading_deg": 0, "sight": "dialog"}|} (),
      one_end );
    ("an end of no known kind", one ~until:{|{"surface": "grass"}|} (), one_end);
    ("an end that says nothing", one ~until:"{}" (), one_end);
    ("no legs", route_of [], "f: described.legs must not be empty.");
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
      "f: described.legs[0].until.heading_deg must be a number from -180 to \
       180." );
    ( "no until",
      route_of [ {|{"leg": "to the huts", "go": {"heading_deg": [0]}}|} ],
      "f: described.legs[0].until is missing." );
    ( "a ground that has no name here",
      one ~until:{|{"ground": "sand"}|} (),
      "f: described.legs[0].until.ground must be grass or bare, not \"sand\"."
    );
    ( "a side to keep that is no side",
      one ~more:{|"keep": "middle"|} (),
      "f: described.legs[0].keep must be left or right, not \"middle\"." );
    ( "a slope that is neither down nor up",
      one ~more:{|"slope": "steep"|} (),
      "f: described.legs[0].slope must be down or up, not \"steep\"." );
    ( "a drop on no side",
      one ~more:{|"drop": ["left", "ahead"]|} (),
      "f: described.legs[0].drop must be left or right, not \"ahead\"." );
    ( "two legs of one name",
      route_of [ first_leg; last_leg; last_leg ],
      "f: described: two legs are named \"to the huts\"." );
    ( "a landmark to confirm that is not described",
      one ~more:{|"confirm": ["huts", "tower"]|} (),
      "f: described: leg \"to the huts\": the landmark \"tower\" is not \
       described." );
    ( "a landmark as the end that is not described",
      one ~until:{|{"landmark": "tower"}|} (),
      "f: described: leg \"to the huts\": the landmark \"tower\" is not \
       described." );
    ( "a landmark as the end that nothing reads",
      one ~until:{|{"landmark": "tree"}|} (),
      "f: described: landmark \"tree\": read_by names no reader, but it ends \
       the leg \"to the huts\"." );
    ( "a sight that is not described",
      one ~until:{|{"sight": "fade"}|} (),
      "f: described: leg \"to the huts\": the sight \"fade\" is not described."
    );
  ]

let landmark_refusals =
  [
    ( "an end whose reader has no name",
      landmarks_of
        ~landmarks:
          [ {|{"landmark": "huts", "looks": "huts", "read_by": " "}|}; tree ]
        (),
      "f: described: landmark \"huts\": read_by names no reader, but it ends \
       the leg \"over the lawn\"." );
    ( "a sight nothing reads",
      landmarks_of ~sights:[ {|{"sight": "dialog", "looks": "a text box"}|} ] (),
      "f: described: sight \"dialog\": read_by names no reader, but it ends \
       the leg \"to the huts\"." );
    ( "two landmarks of one name",
      landmarks_of ~landmarks:[ huts; tree; huts ] (),
      "f: described: two landmarks are named \"huts\"." );
    ( "two sights of one name",
      landmarks_of ~sights:[ dialog; dialog ] (),
      "f: described: two sights are named \"dialog\"." );
    ( "a landmark no leg names",
      landmarks_of
        ~landmarks:[ huts; tree; {|{"landmark": "tower", "looks": "tall"}|} ]
        (),
      "f: described: landmark \"tower\": no leg names it." );
    ( "an unknown field of a landmark",
      landmarks_of
        ~landmarks:[ {|{"landmark": "huts", "looks": "huts", "at": [1, 2]}|} ]
        (),
      "f: described.landmarks[0].at is not a known field." );
    ( "an unknown field of a sight",
      landmarks_of
        ~sights:[ {|{"sight": "dialog", "looks": "a text box", "for_s": 1}|} ]
        (),
      "f: described.sights[0].for_s is not a known field." );
  ]

let suite =
  "described_route"
  >::: [
         "a route decodes" >:: decodes;
         "its landmarks decode" >:: decodes_landmarks;
         "a sight may have a landmark's name"
         >:: takes
               (landmarks_of
                  ~sights:
                    [
                      dialog;
                      {|{"sight": "huts", "looks": "a sign", "read_by": "x"}|};
                    ]
                  ());
       ]
       @ List.map needs [ "legs"; "landmarks"; "sights" ]
       @ List.map
           (fun (name, route, error) ->
             "refuses " ^ name >:: refused route error)
           route_refusals
       @ List.map
           (fun (name, landmarks, error) ->
             "refuses " ^ name >:: refused ~landmarks good error)
           landmark_refusals

let () = run_test_tt_main suite
