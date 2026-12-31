(* Decoding FireRed's places table (Place_table and Towns) from inline JSON:
   all object kinds, key-order independence across every level, rejection of
   unknown fields, and malformed-input errors. *)

open OUnit2
open Matchers
open Frlg_places

type tile_pos = Grid_geometry.Tile_pos.t = { x : int; y : int }
[@@deriving test_matcher, show]

type direction = Grid_geometry.Direction.t = North | East | South | West
[@@deriving show]

type map_object = Place_table.map_object =
  | Npc of string
  | Item of string
  | Hidden_item of string
  | Warp of { warp : string; to_map : string }
  | Not_in_maps of { what : string; tile : tile_pos option }
[@@deriving show]

type place = Place_table.place = {
  name : string;
  map : string;
  stand : tile_pos;
  facing : direction;
  map_object : map_object;
}
[@@deriving test_matcher, show]

type town = Towns.town = {
  key : string;
  nurse : string;
  fly : string;
  mart : string option;
  pc : string option;
  outside : string option;
}
[@@deriving test_matcher, show]

let parse text =
  Place_table.parse ~source:"t.json" (Yojson.Safe.from_string text)

let is_error_text text = is_error_and_holds (equal_to ~printer:Fun.id text)
let is_direction d = equal_to ~printer:show_direction d
let is_map_object o = equal_to ~printer:show_map_object o

let is_tile x y =
  match_tile_pos
    ~x:(equal_to ~printer:string_of_int x)
    ~y:(equal_to ~printer:string_of_int y)

let one_place place_json =
  Printf.sprintf
    {|{"format": "gamepilot-places/1", "game": "frlg", "places": {"a": %s}}|}
    place_json

let place_with_object obj_json =
  one_place
    (Printf.sprintf
       {|{"map": "M", "object": %s, "stand": [1, 2], "facing": "north"}|}
       obj_json)

let is_place name ~map ~x ~y ~facing ~map_object =
  match_place
    ~name:(equal_to ~printer:Fun.id name)
    ~map:(equal_to ~printer:Fun.id map)
    ~stand:(is_tile x y) ~facing:(is_direction facing)
    ~map_object:(is_map_object map_object)

let is_town key ~nurse ~fly ~mart ~pc ~outside =
  match_town
    ~key:(equal_to ~printer:Fun.id key)
    ~nurse:(equal_to ~printer:Fun.id nurse)
    ~fly:(equal_to ~printer:Fun.id fly)
    ~mart:(equal_to ~printer:[%show: string option] mart)
    ~pc:(equal_to ~printer:[%show: string option] pc)
    ~outside:(equal_to ~printer:[%show: string option] outside)

let test_all_object_kinds _ =
  let json =
    {|{"format": "gamepilot-places/1", "game": "frlg", "places": {
        "p_npc": {"map": "M1", "object": {"npc": "S_Npc"}, "stand": [1, 2], "facing": "north"},
        "p_item": {"map": "M2", "object": {"item": "S_Item"}, "stand": [3, 4], "facing": "east"},
        "p_hidden": {"map": "M3", "object": {"hidden_item": "F_Hid"}, "stand": [5, 6], "facing": "south"},
        "p_warp": {"map": "M4", "object": {"warp": "warp_0", "to_map": "Dest"}, "stand": [7, 8], "facing": "west"},
        "p_note": {"map": "M5", "object": {"not_in_maps": "a spot"}, "stand": [9, 10], "facing": "north"},
        "p_note_tile": {"map": "M6", "object": {"not_in_maps": "pc", "tile": [11, 1]}, "stand": [11, 2], "facing": "north"}
      }}|}
  in
  assert_that
    (Result.map Place_table.places (parse json))
    (is_ok_and_holds
       (elements_are
          [
            is_place "p_npc" ~map:"M1" ~x:1 ~y:2 ~facing:North
              ~map_object:(Npc "S_Npc");
            is_place "p_item" ~map:"M2" ~x:3 ~y:4 ~facing:East
              ~map_object:(Item "S_Item");
            is_place "p_hidden" ~map:"M3" ~x:5 ~y:6 ~facing:South
              ~map_object:(Hidden_item "F_Hid");
            is_place "p_warp" ~map:"M4" ~x:7 ~y:8 ~facing:West
              ~map_object:(Warp { warp = "warp_0"; to_map = "Dest" });
            is_place "p_note" ~map:"M5" ~x:9 ~y:10 ~facing:North
              ~map_object:(Not_in_maps { what = "a spot"; tile = None });
            is_place "p_note_tile" ~map:"M6" ~x:11 ~y:2 ~facing:North
              ~map_object:
                (Not_in_maps { what = "pc"; tile = Some { x = 11; y = 1 } });
          ]))

let test_warp_key_order_independent _ =
  let json = place_with_object {|{"to_map": "Dest", "warp": "warp_2"}|} in
  assert_that
    (Result.map Place_table.places (parse json))
    (is_ok_and_holds
       (elements_are
          [
            is_place "a" ~map:"M" ~x:1 ~y:2 ~facing:North
              ~map_object:(Warp { warp = "warp_2"; to_map = "Dest" });
          ]))

let test_not_in_maps_key_order_independent _ =
  let json = place_with_object {|{"tile": [4, 5], "not_in_maps": "a bench"}|} in
  assert_that
    (Result.map Place_table.places (parse json))
    (is_ok_and_holds
       (elements_are
          [
            is_place "a" ~map:"M" ~x:1 ~y:2 ~facing:North
              ~map_object:
                (Not_in_maps { what = "a bench"; tile = Some { x = 4; y = 5 } });
          ]))

let test_top_place_and_town_key_order_independent _ =
  let json =
    {|{"towns": {"lav": {"outside": "lav_out", "pc": "lav_pc", "mart": "lav_mart",
                         "fly": "LavenderTown", "nurse": "lav_nurse"}},
       "places": {
         "lav_nurse": {"facing": "north", "stand": [7, 4], "object": {"npc": "N"}, "map": "C"},
         "lav_mart": {"stand": [4, 3], "map": "M", "facing": "west", "object": {"npc": "K"}},
         "lav_pc": {"object": {"tile": [11, 1], "not_in_maps": "pc"}, "facing": "north", "map": "C", "stand": [11, 2]},
         "lav_out": {"facing": "south", "object": {"to_map": "C", "warp": "warp_1"}, "stand": [6, 6], "map": "L"}
       },
       "game": "frlg",
       "format": "gamepilot-places/1"}|}
  in
  assert_that
    (Result.map (fun t -> Towns.towns (Place_table.towns t)) (parse json))
    (is_ok_and_holds
       (elements_are
          [
            is_town "lav" ~nurse:"lav_nurse" ~fly:"LavenderTown"
              ~mart:(Some "lav_mart") ~pc:(Some "lav_pc")
              ~outside:(Some "lav_out");
          ]))

let test_unknown_town_field_rejected _ =
  let json =
    {|{"format": "gamepilot-places/1", "game": "frlg",
       "places": {"x_nurse": {"map": "M", "object": {"npc": "N"}, "stand": [1, 2], "facing": "north"}},
       "towns": {"x": {"nurse": "x_nurse", "fly": "X", "mrta": "x_mart"}}}|}
  in
  assert_that (parse json)
    (is_error_text "t.json: towns.x.mrta is not a known field.")

let test_towns_parse_unknown_field_rejected _ =
  let json =
    Yojson.Safe.from_string
      {|{"x": {"nurse": "x_nurse", "fly": "X", "outisde": "x_out"}}|}
  in
  assert_that
    (Towns.parse ~where:"t.json: " ~places:[ "x_nurse" ] json)
    (is_error_text "t.json: towns.x.outisde is not a known field.")

let test_unknown_top_and_place_fields_rejected _ =
  assert_that
    (parse {|{"format": "gamepilot-places/1", "places": {}, "extra": true}|})
    (is_error_text "t.json: extra is not a known field.");
  assert_that
    (parse
       (one_place
          {|{"map": "M", "object": {"npc": "S"}, "stand": [1, 2], "facing": "north", "note": "x"}|}))
    (is_error_text "t.json: places.a.note is not a known field.")

let test_unknown_object_fields_rejected_regardless_of_order _ =
  assert_that
    (parse (place_with_object {|{"npc": "S", "extra": 1}|}))
    (is_error_text "t.json: places.a.object.extra is not a known field.");
  assert_that
    (parse (place_with_object {|{"extra": 1, "npc": "S"}|}))
    (is_error_text "t.json: places.a.object.extra is not a known field.");
  assert_that
    (parse
       (place_with_object {|{"to_map": "Dest", "extra": 1, "warp": "warp_0"}|}))
    (is_error_text "t.json: places.a.object.extra is not a known field.");
  assert_that
    (parse
       (place_with_object {|{"extra": 1, "tile": [1, 2], "not_in_maps": "x"}|}))
    (is_error_text "t.json: places.a.object.extra is not a known field.")

let test_object_kind_errors _ =
  let none_err =
    "t.json: places.a.object.names none of npc, item, hidden_item, warp, \
     not_in_maps."
  in
  assert_that (parse (place_with_object {|{}|})) (is_error_text none_err);
  assert_that
    (parse (place_with_object {|{"sign": "s"}|}))
    (is_error_text none_err);
  assert_that
    (parse (place_with_object {|{"to_map": "Dest"}|}))
    (is_error_text none_err);
  assert_that
    (parse (place_with_object {|{"npc": "a", "item": "b"}|}))
    (is_error_text
       "t.json: places.a.object.names more than one kind (npc, item).");
  assert_that
    (parse (place_with_object {|{"item": "b", "npc": "a"}|}))
    (is_error_text
       "t.json: places.a.object.names more than one kind (npc, item).")

let test_object_field_errors _ =
  assert_that
    (parse (place_with_object {|{"warp": "warp_0"}|}))
    (is_error_text "t.json: places.a.object.to_map is missing.");
  assert_that
    (parse (place_with_object {|{"tile": [1], "not_in_maps": "x"}|}))
    (is_error_text "t.json: places.a.object.tile is not [x, y].");
  assert_that
    (parse (place_with_object {|{"npc": 42}|}))
    (is_error_text "t.json: places.a.object.npc is not a string.")

let test_place_and_top_errors _ =
  assert_that (parse {|[]|})
    (is_error_text "t.json: the table is not an object.");
  assert_that
    (parse {|{"format": "bad/1", "places": {}}|})
    (is_error_text "t.json: format is \"bad/1\", not gamepilot-places/1.");
  assert_that
    (parse {|{"format": "gamepilot-places/1"}|})
    (is_error_text "t.json: places is missing.");
  assert_that
    (parse
       (one_place
          {|{"map": "M", "object": {"npc": "S"}, "stand": [1, 2], "facing": "up"}|}))
    (is_error_text "t.json: places.a.facing \"up\" is not a direction.");
  assert_that
    (parse
       (one_place
          {|{"map": "M", "object": {"npc": "S"}, "stand": [1], "facing": "south"}|}))
    (is_error_text "t.json: places.a.stand is not [x, y].")

let test_town_errors _ =
  let with_towns towns_json =
    Printf.sprintf
      {|{"format": "gamepilot-places/1",
         "places": {"x_nurse": {"map": "M", "object": {"npc": "N"}, "stand": [1, 2], "facing": "north"}},
         "towns": %s}|}
      towns_json
  in
  assert_that
    (parse (with_towns {|[]|}))
    (is_error_text "t.json: towns is not an object.");
  assert_that
    (parse (with_towns {|{"x": []}|}))
    (is_error_text "t.json: towns.x.is not an object.");
  assert_that
    (parse (with_towns {|{"x": {"fly": "X"}}|}))
    (is_error_text "t.json: towns.x.nurse is missing.");
  assert_that
    (parse (with_towns {|{"x": {"nurse": "x_nurse"}}|}))
    (is_error_text "t.json: towns.x.fly is missing.");
  assert_that
    (parse
       (with_towns
          {|{"x": {"nurse": "x_nurse", "fly": "X", "mart": "missing"}}|}))
    (is_error_text "t.json: towns.x.mart missing is not a place of the table.");
  assert_that
    (parse (with_towns {|{"x": {"nurse": "x_nurse", "fly": "X", "pc": null}}|}))
    (is_error_text "t.json: towns.x.pc is not a string.")

let test_omitted_towns_defaults_to_empty _ =
  let json = {|{"format": "gamepilot-places/1", "places": {}}|} in
  assert_that
    (Result.map (fun t -> Towns.towns (Place_table.towns t)) (parse json))
    (is_ok_and_holds (elements_are []))

let () =
  run_test_tt_main
    ("places_decode"
    >::: [
           "decodes every object kind" >:: test_all_object_kinds;
           "warp object is key-order independent"
           >:: test_warp_key_order_independent;
           "not_in_maps object is key-order independent"
           >:: test_not_in_maps_key_order_independent;
           "top-level, place, and town keys are order independent"
           >:: test_top_place_and_town_key_order_independent;
           "unknown town field is rejected via Place_table.parse"
           >:: test_unknown_town_field_rejected;
           "unknown town field is rejected via Towns.parse"
           >:: test_towns_parse_unknown_field_rejected;
           "unknown top-level and place fields are rejected"
           >:: test_unknown_top_and_place_fields_rejected;
           "unknown object fields are rejected regardless of key order"
           >:: test_unknown_object_fields_rejected_regardless_of_order;
           "object kind errors (none and multiple)" >:: test_object_kind_errors;
           "object field errors" >:: test_object_field_errors;
           "top-level and place errors" >:: test_place_and_top_errors;
           "town errors" >:: test_town_errors;
           "omitted towns defaults to empty"
           >:: test_omitted_towns_defaults_to_empty;
         ])
