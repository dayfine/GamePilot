(* A route's walk as described (Described_route_decode): a small one made up here
   decodes to typed legs, and each thing the format refuses, put into it one at
   a time, is refused with an error that names it. *)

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

let route_of legs = Printf.sprintf {|"legs": [%s]|} (String.concat ", " legs)

let huts =
  {|{"landmark": "huts", "looks": "white huts", "read_by": "hut finder",
     "on_legs": ["to the huts"]}|}

let dialog =
  {|{"sight": "dialog", "looks": "a text box", "read_by": "dialog reader"}|}

let landmarks_of ?(huts = huts) ?(dialog = dialog) () =
  Printf.sprintf {|"landmarks": [%s], "sights": [%s]|} huts dialog

let decode ?(landmarks = landmarks_of ()) route =
  Printf.sprintf {|{"described": {%s, %s}}|} route landmarks
  |> Yojson.Safe.from_string |> Yojson.Safe.Util.to_assoc
  |> Sv_plan_format.Described_route_decode.described ~where:"f: "

let good = route_of [ first_leg; turning_leg; last_leg ]
let show_error = function Ok () -> "Ok" | Error e -> "Error " ^ e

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
                on_legs = [ "to the huts" ];
              };
            ],
            [
              {
                name = "dialog";
                looks = "a text box";
                read_by = Some "dialog reader";
              };
            ] )))

(* Each kind is looked up on its own, so a name may be used once in each; and
   a landmark may be looked for on legs that do not show it. *)
let takes landmarks _ =
  assert_that
    (Result.map ignore (decode ~landmarks good))
    (equal_to ~printer:show_error (Ok ()))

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

let route_refusals =
  [
    ( "an unknown field",
      good ^ {|, "room": 1|},
      "f: described.room is not a known field." );
    ( "an unknown field of a leg",
      one ~more:{|, "pass": []|} (),
      "f: described.legs[0].pass is not a known field." );
    ( "an unknown field of go",
      one ~go:{|{"heading_deg": [0], "bends": "left"}|} (),
      "f: described.legs[0].go.bends is not a known field." );
    ( "an unknown field of a surface",
      one ~shows:{|{"surface": "grass", "at_least": 0.5, "for_s": 1}|} (),
      "f: described.legs[0].shows.for_s is not a known field." );
    ( "a second kind of end",
      one ~until:{|{"heading_deg": 0, "sight": "dialog"}|} (),
      "f: described.legs[0].until.sight is not a known field." );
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
    ( "no shows",
      route_of
        [
          {|{"leg": "to the huts", "go": {"heading_deg": [0]},
             "until": {"heading_deg": 0}}|};
        ],
      "f: described.legs[0].shows is missing." );
    ( "no until",
      route_of
        [
          {|{"leg": "to the huts", "go": {"heading_deg": [0]},
             "shows": {"landmark": "huts"}}|};
        ],
      "f: described.legs[0].until is missing." );
    ( "a share over 1",
      one ~shows:{|{"surface": "grass", "at_least": 1.1}|} (),
      "f: described.legs[0].shows.at_least must be a number from 0 to 1." );
    ( "a share under 0",
      one ~until:{|{"surface": "grass", "at_most": -0.1}|} (),
      "f: described.legs[0].until.at_most must be a number from 0 to 1." );
    ( "a surface without a share",
      one ~shows:{|{"surface": "grass"}|} (),
      "f: described.legs[0].shows.surface needs one of at_least and at_most." );
    ( "a surface nothing reads",
      one ~until:{|{"surface": "rock_trail", "at_least": 0.5}|} (),
      "f: described.legs[0].until.surface: a described route takes only grass, \
       not \"rock_trail\"." );
    ( "two legs of one name",
      route_of [ first_leg; last_leg; last_leg ],
      "f: described: two legs are named \"to the huts\"." );
    ( "a landmark that is not described",
      one ~shows:{|{"landmark": "tower"}|} (),
      "f: described: leg \"to the huts\": the landmark \"tower\" is not \
       described." );
    ( "a sight that is not described",
      one ~until:{|{"sight": "fade"}|} (),
      "f: described: leg \"to the huts\": the sight \"fade\" is not described."
    );
  ]

let unread_huts read_by =
  landmarks_of
    ~huts:
      (Printf.sprintf
         {|{"landmark": "huts", "looks": "white huts",%s
            "on_legs": ["to the huts"]}|}
         read_by)
    ()

let huts_on legs =
  landmarks_of
    ~huts:
      (Printf.sprintf
         {|{"landmark": "huts", "looks": "white huts", "read_by": "hut finder",
            "on_legs": [%s]}|}
         legs)
    ()

let landmark_refusals =
  [
    ( "a landmark nothing reads",
      unread_huts "",
      "f: described: landmark \"huts\": read_by names no reader, but the leg \
       \"to the huts\" looks for it." );
    ( "a landmark with an empty reader",
      unread_huts {| "read_by": " ",|},
      "f: described: landmark \"huts\": read_by names no reader, but the leg \
       \"to the huts\" looks for it." );
    ( "a sight nothing reads",
      landmarks_of ~dialog:{|{"sight": "dialog", "looks": "a text box"}|} (),
      "f: described: sight \"dialog\": read_by names no reader, but the leg \
       \"to the huts\" looks for it." );
    ( "two landmarks of one name",
      landmarks_of ~huts:(huts ^ ", " ^ huts) (),
      "f: described: two landmarks are named \"huts\"." );
    ( "two sights of one name",
      landmarks_of ~dialog:(dialog ^ ", " ^ dialog) (),
      "f: described: two sights are named \"dialog\"." );
    ( "a landmark on a leg that is not there",
      huts_on {|"to the huts", "to the tower"|},
      "f: described: landmark \"huts\": there is no leg \"to the tower\"." );
    ( "a landmark shown on a leg that on_legs leaves out",
      huts_on {|"round the bend"|},
      "f: described: landmark \"huts\": the leg \"to the huts\" shows it, but \
       on_legs leaves that leg out." );
    ( "an unknown field of a landmark",
      unread_huts {| "at": [1, 2],|},
      "f: described.landmarks[0].at is not a known field." );
    ( "an unknown field of a sight",
      landmarks_of
        ~dialog:{|{"sight": "dialog", "looks": "a text box", "for_s": 1}|} (),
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
                  ~dialog:
                    (dialog
                   ^ {|, {"sight": "huts", "looks": "a sign", "read_by": "x"}|}
                    )
                  ());
         "a landmark may be on more legs than show it"
         >:: takes (huts_on {|"round the bend", "to the huts"|});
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
