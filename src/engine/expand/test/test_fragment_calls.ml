(* Fragment calls expanded with a made-up table: a parameter of kind "shop"
   whose clerk the game looks up, ids from the call's, the call's why and
   skip_if (after the event's own), and the errors. *)

module T = Engine_expand.Fragment_table

let table_json =
  {|{"format": "gamepilot-fragments/1", "game": "test", "fragments": {
      "buy_at": {"params": {"shop": "shop"}, "events": [
        {"id": "walk", "kind": "route", "args": {"target": {"place": "{shop.clerk}"}},
         "why": "to the clerk of {shop}"},
        {"id": "", "kind": "talk"}]}}}|}

let table =
  Result.get_ok (T.parse ~source:"f.json" (Yojson.Safe.from_string table_json))

let resolve ~kind value ~field =
  match (kind, value, field) with
  | "shop", "corner", None -> Ok "corner"
  | "shop", "corner", Some "clerk" -> Ok "corner_clerk"
  | "shop", _, Some f when f <> "clerk" -> Error ("a shop has no " ^ f)
  | _ -> Error ("no shop " ^ value)

let expanded =
  Expand_cases.expanded (Engine_expand.Fragment_calls.expand table resolve)

let case = Expand_cases.case

(* A fragment event with its own skip_if. *)
let skipping =
  Result.get_ok
    (T.parse ~source:"f.json"
       (Yojson.Safe.from_string
          {|{"format": "gamepilot-fragments/1", "game": "test", "fragments": {
              "fly_to": {"params": {"shop": "shop"}, "events": [
                {"id": "fly", "kind": "game_action", "skip_if": ["on_map:{shop}"]}]}}}|}))

let expanded_skipping =
  Expand_cases.expanded (Engine_expand.Fragment_calls.expand skipping resolve)

(* A fragment with a number, alone in a field and inside a sentence. *)
let training =
  Result.get_ok
    (T.parse ~source:"f.json"
       (Yojson.Safe.from_string
          {|{"format": "gamepilot-fragments/1", "game": "test", "fragments": {
              "train": {"params": {"level": "number"}, "events": [
                {"id": "", "kind": "game_action", "args": {"target_level": "{level}"}, "why": "to level {level}"}]},
              "catch": {"params": {"species": "strings"}, "events": [
                {"id": "", "kind": "game_action", "args": {"uncaught": "{species}"}, "skip_if": ["caught:{species}"]}]},
              "field_of_number": {"params": {"level": "number"}, "events": [
                {"id": "", "kind": "talk", "why": "{level.clerk}"}]}}}|}))

let expanded_training call =
  Expand_cases.expanded
    (Engine_expand.Fragment_calls.expand training resolve)
    [ call ]

let parse text () =
  match T.parse ~source:"f.json" (Yojson.Safe.from_string text) with
  | Ok t ->
      String.concat ", "
        (List.map (fun (f : T.fragment) -> f.name) (T.fragments t))
  | Error e -> e

let one_fragment events =
  Printf.sprintf
    {|{"format": "gamepilot-fragments/1", "game": "test", "fragments": {
        "f": {"params": {"a": "shop"}, "events": [%s]}}}|}
    events

let () =
  Table_test.run "fragment_calls"
    [
      case "a call: the fragment's events, filled in, ids from the call's"
        (expanded
           [
             {|{"id": "buy", "fragment": "buy_at", "args": {"shop": "corner"}, "why": "stock up", "skip_if": ["stocked"]}|};
           ])
        {|{"id":"buy.walk","kind":"route","args":{"target":{"place":"corner_clerk"}},"why":"to the clerk of corner","skip_if":["stocked"]}
{"id":"buy","kind":"talk","skip_if":["stocked"],"why":"stock up"}|};
      case "a call with no id: the fragment's own ids"
        (expanded [ {|{"fragment": "buy_at", "args": {"shop": "corner"}}|} ])
        {|{"id":"walk","kind":"route","args":{"target":{"place":"corner_clerk"}},"why":"to the clerk of corner"}
{"id":"","kind":"talk"}|};
      case "an event's own skip_if, then the call's"
        (expanded_skipping
           [
             {|{"id": "go", "fragment": "fly_to", "args": {"shop": "corner"}, "skip_if": ["stocked"]}|};
           ])
        {|{"id":"go.fly","kind":"game_action","skip_if":["on_map:corner","stocked"]}|};
      case "an event's own skip_if alone"
        (expanded_skipping
           [
             {|{"id": "go", "fragment": "fly_to", "args": {"shop": "corner"}}|};
           ])
        {|{"id":"go.fly","kind":"game_action","skip_if":["on_map:corner"]}|};
      case "a number: a JSON number alone in a field, its digits in a sentence"
        (expanded_training
           {|{"id": "x", "fragment": "train", "args": {"level": 28}}|})
        {|{"id":"x","kind":"game_action","args":{"target_level":28},"why":"to level 28"}|};
      case "strings: a JSON list alone in a field, joined inside a string"
        (expanded_training
           {|{"id": "x", "fragment": "catch", "args": {"species": ["a", "b"]}}|})
        {|{"id":"x","kind":"game_action","args":{"uncaught":["a","b"]},"skip_if":["caught:a,b"]}|};
      case "a string for strings"
        (expanded_training
           {|{"id": "x", "fragment": "catch", "args": {"species": "a"}}|})
        "t: checkpoint.events[0]: args.species is not a list of strings.";
      case "a string for a number"
        (expanded_training
           {|{"id": "x", "fragment": "train", "args": {"level": "28"}}|})
        "t: checkpoint.events[0]: args.level is not a whole number.";
      case "a number for a string"
        (expanded
           [ {|{"id": "x", "fragment": "buy_at", "args": {"shop": 3}}|} ])
        "t: checkpoint.events[0]: args.shop is not a string.";
      case "a field of a number"
        (expanded_training
           {|{"id": "x", "fragment": "field_of_number", "args": {"level": 28}}|})
        "t: checkpoint.events[0]: a number has no clerk";
      case "events that call no fragment are left as they are"
        (expanded [ {|{"id": "x", "kind": "talk"}|} ])
        {|{"id":"x","kind":"talk"}|};
      case "calls in a branch's arms: each arm's events, filled in"
        (expanded
           [
             {|{"id": "b", "kind": "branch", "when": "c", "then": [{"id": "buy", "fragment": "buy_at", "args": {"shop": "corner"}}], "else": [{"id": "x", "kind": "talk"}, {"fragment": "buy_at", "args": {"shop": "corner"}}]}|};
           ])
        {|{"id":"b","kind":"branch","when":"c","then":[{"id":"buy.walk","kind":"route","args":{"target":{"place":"corner_clerk"}},"why":"to the clerk of corner"},{"id":"buy","kind":"talk"}],"else":[{"id":"x","kind":"talk"},{"id":"walk","kind":"route","args":{"target":{"place":"corner_clerk"}},"why":"to the clerk of corner"},{"id":"","kind":"talk"}]}|};
      case "a misspelt fragment in a branch's arm: the error names the arm"
        (expanded
           [
             {|{"id": "b", "kind": "branch", "when": "c", "then": [], "else": [{"id": "x", "fragment": "buy_ta", "args": {}}]}|};
           ])
        "t: checkpoint.events[0]: else.events[0]: no fragment \"buy_ta\"; did \
         you mean buy_at?";
      case "a misspelt fragment suggests the nearest"
        (expanded [ {|{"id": "x", "fragment": "buy_ta", "args": {}}|} ])
        "t: checkpoint.events[0]: no fragment \"buy_ta\"; did you mean buy_at?";
      case "args that are not the fragment's params"
        (expanded
           [ {|{"id": "x", "fragment": "buy_at", "args": {"town": "a"}}|} ])
        "t: checkpoint.events[0]: buy_at takes args shop, not town.";
      case "a field a call does not take"
        (expanded
           [
             {|{"id": "x", "fragment": "buy_at", "kind": "talk", "args": {"shop": "corner"}}|};
           ])
        "t: checkpoint.events[0]: kind is not a field a fragment call takes.";
      case "the game's error for an unknown key"
        (expanded
           [ {|{"id": "x", "fragment": "buy_at", "args": {"shop": "mall"}}|} ])
        "t: checkpoint.events[0]: no shop mall";
      case "a table's fragments" (parse table_json) "buy_at";
      case "a placeholder that names no parameter"
        (parse
           (one_fragment
              {|{"id": "", "kind": "route", "args": {"target": {"place": "{b.clerk}"}}}|}))
        "f.json: fragments.f.events[0].{b} names no parameter.";
      case "an event without an id"
        (parse (one_fragment {|{"kind": "talk"}|}))
        "f.json: fragments.f.events[0].id is missing.";
    ]
