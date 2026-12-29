(* A walk's file of legs (Route_legs_decode): the example of the design page and
   a walk made up here decode to typed legs, and faults put into a small good
   file one at a time are each refused with an error that names them. *)
open OUnit2
open Matchers
open Sv_rules.Route_legs

let decode text =
  Sv_plan_format.Route_legs_decode.route ~where:"f: "
    (Yojson.Safe.from_string text)

let show_error = function Ok () -> "Ok" | Error e -> "Error " ^ e

(* What a leg says nothing of. *)
let plain name until =
  {
    name;
    note = None;
    go = Ahead;
    toward = None;
    keep = None;
    slope = None;
    beside = { left = None; right = None };
    until;
  }

let station_2_to_3 =
  {|{
  "legs": [
    {"leg": "along the slope, down to the river", "go": "right",
     "slope": "down", "beside": {"left": "river", "right": "wall"},
     "until": {"ground": "bare", "after": "grass"}},
    {"leg": "across the river", "go": "ahead",
     "until": {"ground": "grass", "after": "bare"}},
    {"leg": "past the tree", "go": "ahead",
     "pass": {"landmark": "tree", "on": "right"},
     "until": {"in_sight": "huts"}},
    {"leg": "to the huts", "go": "ahead", "to": "huts",
     "until": {"scene": "dialog"}}
  ],
  "landmarks": {
    "tree": {"looks": "a single tree on the far bank",
             "read_by": "lone_tree"},
    "huts": {"looks": "white hexagonal huts with blue roof edges",
             "read_by": "station_huts"}
  }
}|}

let decodes text ~legs ~landmarks _ =
  assert_that
    (Result.map (fun route -> (route.legs, route.landmarks)) (decode text))
    (is_ok_and_holds (pair (equal_to legs) (equal_to landmarks)))

let the_design_example =
  decodes station_2_to_3
    ~legs:
      [
        {
          (plain "along the slope, down to the river"
             (On_ground { ground = Bare; after = Some Grass }))
          with
          go = To_the Right;
          slope = Some Down;
          beside = { left = Some River; right = Some Wall };
        };
        plain "across the river"
          (On_ground { ground = Grass; after = Some Bare });
        {
          (plain "past the tree" (In_sight "huts")) with
          toward = Some (Pass { landmark = "tree"; on = Right });
        };
        { (plain "to the huts" (Scene Dialog)) with toward = Some (To "huts") };
      ]
    ~landmarks:
      [
        {
          name = "tree";
          looks = "a single tree on the far bank";
          read_by = "lone_tree";
        };
        {
          name = "huts";
          looks = "white hexagonal huts with blue roof edges";
          read_by = "station_huts";
        };
      ]

(* The words the example has not. *)
let the_other_words =
  decodes
    {|{
  "legs": [
    {"leg": "past the rock", "note": "it is red", "go": "left",
     "keep": "right", "slope": "up", "beside": {"left": "drop"},
     "pass": {"landmark": "rock", "on": "left"}, "until": {"passed": "rock"}},
    {"leg": "along the fence", "go": "ahead", "keep": "left",
     "beside": {"right": "fence"}, "until": {"ground": "grass"}},
    {"leg": "into the dark", "go": "ahead", "until": {"scene": "fade"}}
  ],
  "landmarks": {"rock": {"looks": "a red rock", "read_by": "rocks"}}
}|}
    ~legs:
      [
        {
          name = "past the rock";
          note = Some "it is red";
          go = To_the Left;
          toward = Some (Pass { landmark = "rock"; on = Left });
          keep = Some Right;
          slope = Some Up;
          beside = { left = Some Drop; right = None };
          until = Passed "rock";
        };
        {
          (plain "along the fence" (On_ground { ground = Grass; after = None })) with
          keep = Some Left;
          beside = { left = None; right = Some Fence };
        };
        plain "into the dark" (Scene Fade);
      ]
    ~landmarks:[ { name = "rock"; looks = "a red rock"; read_by = "rocks" } ]

let huts = {|"huts": {"looks": "white huts", "read_by": "station_huts"}|}

(* A good file of one leg to the huts, but for what is given. *)
let file ?(go = {|"go": "ahead",|}) ?(more = {|"to": "huts",|})
    ?(until = {|{"scene": "dialog"}|}) ?(legs_after = "") ?(landmarks = huts)
    ?(after = "") () =
  Printf.sprintf
    {|{"legs": [{"leg": "on", %s %s "until": %s}%s], "landmarks": {%s}%s}|} go
    more until legs_after landmarks after

let is_read text _ =
  assert_that
    (Result.map ignore (decode text))
    (equal_to ~printer:show_error (Ok ()))

let in_sight_of_huts = {|{"in_sight": "huts"}|}

let one_end =
  "f: legs[0].until must have one of in_sight, passed, ground (which may have \
   after) and scene."

let refusals =
  [
    ("a file that is no object", "[]", "f: the file is not a JSON object.");
    ( "an unknown field",
      file ~after:{|, "ground": "lawn"|} (),
      "f: ground is not a known field." );
    ("a file without legs", {|{"landmarks": {}}|}, "f: legs is missing.");
    ("an empty list of legs", {|{"legs": []}|}, "f: there are no legs.");
    ( "a heading",
      file ~more:{|"to": "huts", "heading_deg": 30,|} (),
      "f: legs[0].heading_deg is not a known field." );
    ("a leg without go", file ~go:"" (), "f: legs[0].go is missing.");
    ( "going nowhere known",
      file ~go:{|"go": "back",|} (),
      "f: legs[0].go must be ahead or left or right, not \"back\"." );
    ( "to and pass in one leg",
      file ~more:{|"to": "huts", "pass": {"landmark": "huts", "on": "left"},|}
        (),
      "f: legs[0].to and pass are not for one leg." );
    ( "passing on no side",
      file ~more:{|"pass": {"landmark": "huts"},|} (),
      "f: legs[0].pass.on is missing." );
    ( "an unknown field of pass",
      file ~more:{|"pass": {"landmark": "huts", "on": "left", "by_m": 3},|} (),
      "f: legs[0].pass.by_m is not a known field." );
    ( "a beside of no side",
      file ~more:{|"to": "huts", "beside": {},|} (),
      "f: legs[0].beside must name a side." );
    ( "a beside of another side",
      file ~more:{|"to": "huts", "beside": {"ahead": "wall"},|} (),
      "f: legs[0].beside.ahead is not a known field." );
    ( "an unknown neighbour",
      file ~more:{|"to": "huts", "beside": {"left": "sea"},|} (),
      "f: legs[0].beside.left must be wall or drop or fence or river, not \
       \"sea\"." );
    ("no end", file ~until:"{}" (), one_end);
    ( "a second end",
      file ~until:{|{"scene": "fade", "passed": "huts"}|} (),
      one_end );
    ("after on its own", file ~until:{|{"after": "grass"}|} (), one_end);
    ( "an unknown scene",
      file ~until:{|{"scene": "battle"}|} (),
      "f: legs[0].until.scene must be dialog or fade, not \"battle\"." );
    ( "a ground that must come after itself",
      file ~until:{|{"ground": "bare", "after": "bare"}|} (),
      "f: leg \"on\": it ends on the ground it must come from." );
    ( "ending past what the leg runs to",
      file ~until:{|{"passed": "huts"}|} (),
      "f: leg \"on\": it ends past \"huts\", which it does not pass." );
    ( "ending past another landmark than it passes",
      file ~more:{|"pass": {"landmark": "tree", "on": "left"},|}
        ~until:{|{"passed": "huts"}|}
        ~landmarks:(huts ^ {|, "tree": {"looks": "a tree", "read_by": "t"}|})
        (),
      "f: leg \"on\": it ends past \"huts\", which it does not pass." );
    ( "running to what is not described",
      file ~more:{|"to": "tower",|} ~until:in_sight_of_huts (),
      "f: leg \"on\": the landmark \"tower\" is not described." );
    ( "passing what is not described",
      file ~more:{|"pass": {"landmark": "tower", "on": "left"},|}
        ~until:in_sight_of_huts (),
      "f: leg \"on\": the landmark \"tower\" is not described." );
    ( "ending at what is not described",
      file ~until:{|{"in_sight": "tower"}|} (),
      "f: leg \"on\": the landmark \"tower\" is not described." );
    ( "keeping to no known side",
      file ~more:{|"to": "huts", "keep": "odd",|} (),
      "f: legs[0].keep must be left or right, not \"odd\"." );
    ( "an unknown slope",
      file ~more:{|"to": "huts", "slope": "odd",|} (),
      "f: legs[0].slope must be down or up, not \"odd\"." );
    ( "an unknown ground",
      file ~until:{|{"ground": "odd"}|} (),
      "f: legs[0].until.ground must be grass or bare, not \"odd\"." );
    ( "an unknown ground before",
      file ~until:{|{"ground": "bare", "after": "odd"}|} (),
      "f: legs[0].until.after must be grass or bare, not \"odd\"." );
    ( "passing on no known side",
      file ~more:{|"pass": {"landmark": "huts", "on": "odd"},|} (),
      "f: legs[0].pass.on must be left or right, not \"odd\"." );
    ( "passing nothing",
      file ~more:{|"pass": {"on": "left"},|} ~until:in_sight_of_huts (),
      "f: legs[0].pass.landmark is missing." );
    ( "a leg without a name",
      {|{"legs": [{"go": "ahead", "until": {"scene": "fade"}}]}|},
      "f: legs[0].leg is missing." );
    ( "a leg without an end",
      {|{"legs": [{"leg": "on", "go": "ahead"}]}|},
      "f: legs[0].until is missing." );
    ( "a landmark that looks like nothing",
      file ~landmarks:{|"huts": {"read_by": "station_huts"}|} (),
      "f: landmarks.huts.looks is missing." );
    ( "a fault in the second leg",
      file
        ~legs_after:
          {|, {"leg": "off", "go": "ahead", "until": {"in_sight": "tower"}}|}
        (),
      "f: leg \"off\": the landmark \"tower\" is not described." );
    ( "two legs of one name",
      file
        ~legs_after:
          {|, {"leg": "on", "go": "ahead", "until": {"scene": "fade"}}|}
        (),
      "f: two legs are named \"on\"." );
    ( "two landmarks of one name",
      file ~landmarks:(huts ^ ", " ^ huts) (),
      "f: two landmarks are named \"huts\"." );
    ( "a landmark no leg names",
      file
        ~landmarks:(huts ^ {|, "tree": {"looks": "a tree", "read_by": "t"}|})
        (),
      "f: landmark \"tree\": no leg names it." );
    ( "a landmark nothing reads",
      file ~landmarks:{|"huts": {"looks": "white huts"}|} (),
      "f: landmarks.huts.read_by is missing." );
    ( "a reader with a blank name",
      file ~landmarks:{|"huts": {"looks": "white huts", "read_by": " "}|} (),
      "f: landmarks.huts.read_by names no reader." );
    ( "a landmark's place",
      file
        ~landmarks:
          {|"huts": {"looks": "huts", "read_by": "station_huts", "at": [1, 2]}|}
        (),
      "f: landmarks.huts.at is not a known field." );
  ]

let suite =
  "route_legs"
  >::: [
         "the design's example decodes" >:: the_design_example;
         "the other words decode" >:: the_other_words;
         "the small file is good" >:: is_read (file ());
         "a landmark may be named by an end alone"
         >:: is_read (file ~more:"" ~until:in_sight_of_huts ());
         "a walk may have no landmarks"
         >:: is_read
               {|{"legs": [{"leg": "on", "go": "ahead", "until": {"scene": "fade"}}]}|};
       ]
       @ List.map
           (fun (name, text, error) ->
             "refuses " ^ name >:: fun _ ->
             assert_that
               (Result.map ignore (decode text))
               (equal_to ~printer:show_error (Error error)))
           refusals

let () = run_test_tt_main suite
