(* Semantic walk "segments" (Segment_decode, Walk_decode): each segment object
   decodes directly into Walk_args.Timed_sticks moves; malformed objects,
   unknown keys, mixed keys and non-positive durations are errors. *)

open OUnit2
open Matchers
module Walk = Sv_rules.Walk_args

type stick_move = Walk.stick_move = {
  x : float;
  y : float;
  right_stick : float * float;
  hold_ms : int;
  jump : bool;
  dash : bool;
}
[@@deriving show]

type stick_moves = stick_move list [@@deriving show]

let show_corridor_opt = function
  | None -> "None"
  | Some Walk.Grass -> "Some Grass"
  | Some Walk.Cave_stone -> "Some Cave_stone"
  | Some Walk.Rock_trail -> "Some Rock_trail"

let show_result show_ok = function
  | Ok v -> "Ok " ^ show_ok v
  | Error e -> "Error " ^ e

let where = "f: checkpoint.events[0].args."

let decode_walk text =
  match Sv_plan_format.action_of_plan ~game:"sv" "walk" with
  | None -> Error "walk is not an SV event kind"
  | Some read -> (
      match Yojson.Safe.from_string text with
      | `Assoc args -> (
          match read ~where args with
          | Ok (Sv_rules.Action.Move (Walk w)) -> Ok w
          | Ok _ -> Error "not a walk"
          | Error e -> Error e)
      | _ -> Error "args are not an object")

let decode_moves text =
  match decode_walk text with
  | Ok { Walk.path = Timed_sticks moves; _ } -> Ok moves
  | Ok _ -> Error "walk path is not Timed_sticks"
  | Error e -> Error e

let mk ?(right_stick = (0., 0.)) (x, y) hold_ms : Walk.stick_move =
  { x; y; right_stick; hold_ms; jump = false; dash = false }

let assert_moves text expected _ =
  assert_that (decode_moves text)
    (equal_to ~printer:(show_result show_stick_moves) (Ok expected))

let assert_error text _ =
  assert_that
    (Result.is_error (decode_walk text))
    (equal_to ~printer:string_of_bool true)

let test_walk_ms =
  assert_moves {|{"segments": [{"walk_ms": 2000}]}|} [ mk (0., 1.) 2000 ]

let test_back_ms =
  assert_moves {|{"segments": [{"back_ms": 600}]}|} [ mk (0., -1.) 600 ]

let test_turn_standing_pos =
  assert_moves {|{"segments": [{"turn_deg": 44}]}|}
    [ mk ~right_stick:(1., 0.) (0., 0.) 500 ]

let test_turn_walking_neg =
  assert_moves {|{"segments": [{"turn_deg": -22.0, "walk": true}]}|}
    [ mk ~right_stick:(-1., 0.) (0., 1.) 250 ]

let test_turn_rounding =
  assert_moves {|{"segments": [{"turn_deg": 15, "walk": false}]}|}
    [ mk ~right_stick:(1., 0.) (0., 0.) 170 ]

let test_pitch_low =
  assert_moves {|{"segments": [{"pitch": "low"}]}|}
    [
      mk ~right_stick:(0., 1.) (0., 0.) 1500;
      mk ~right_stick:(0., -1.) (0., 0.) 580;
    ]

let test_pitch_level =
  assert_moves {|{"segments": [{"pitch": "level"}]}|}
    [
      mk ~right_stick:(0., 1.) (0., 0.) 1500;
      mk ~right_stick:(0., -1.) (0., 0.) 350;
    ]

let test_sequence_flattens =
  assert_moves
    {|{"segments": [
        {"pitch": "low"},
        {"turn_deg": 44, "walk": true},
        {"walk_ms": 1500},
        {"back_ms": 300}
      ]}|}
    [
      mk ~right_stick:(0., 1.) (0., 0.) 1500;
      mk ~right_stick:(0., -1.) (0., 0.) 580;
      mk ~right_stick:(1., 0.) (0., 1.) 500;
      mk (0., 1.) 1500;
      mk (0., -1.) 300;
    ]

let test_with_timed_sticks_options _ =
  let text =
    {|{"segments": [{"walk_ms": 1000}], "wild": "flee_and_go",
       "dodge_pokemon": true, "no_dialog": true, "corridor": "grass"}|}
  in
  assert_that (decode_moves text)
    (equal_to ~printer:(show_result show_stick_moves) (Ok [ mk (0., 1.) 1000 ]));
  assert_that
    (Result.map
       (fun (w : Walk.t) -> (w.dodge_pokemon, w.no_dialog))
       (decode_walk text))
    (equal_to (Ok (true, true)));
  assert_that
    (Result.map (fun (w : Walk.t) -> w.corridor) (decode_walk text))
    (equal_to ~printer:(show_result show_corridor_opt) (Ok (Some Walk.Grass)))

let suite =
  "segment_decode"
  >::: [
         "walk_ms" >:: test_walk_ms;
         "back_ms" >:: test_back_ms;
         "turn_deg standing positive" >:: test_turn_standing_pos;
         "turn_deg walking negative" >:: test_turn_walking_neg;
         "turn_deg rounding" >:: test_turn_rounding;
         "pitch low" >:: test_pitch_low;
         "pitch level" >:: test_pitch_level;
         "multi-segment sequence flattens" >:: test_sequence_flattens;
         "works with timed_sticks walk options"
         >:: test_with_timed_sticks_options;
         "rejects unknown key" >:: assert_error {|{"segments": [{"foo": 100}]}|};
         "rejects extra key on walk_ms"
         >:: assert_error {|{"segments": [{"walk_ms": 100, "extra": 1}]}|};
         "rejects empty object" >:: assert_error {|{"segments": [{}]}|};
         "rejects non-object element" >:: assert_error {|{"segments": [123]}|};
         "rejects non-list segments" >:: assert_error {|{"segments": {}}|};
         "rejects zero walk_ms"
         >:: assert_error {|{"segments": [{"walk_ms": 0}]}|};
         "rejects negative walk_ms"
         >:: assert_error {|{"segments": [{"walk_ms": -50}]}|};
         "rejects zero back_ms"
         >:: assert_error {|{"segments": [{"back_ms": 0}]}|};
         "rejects negative back_ms"
         >:: assert_error {|{"segments": [{"back_ms": -10}]}|};
         "rejects zero turn_deg"
         >:: assert_error {|{"segments": [{"turn_deg": 0}]}|};
         "rejects zero float turn_deg"
         >:: assert_error {|{"segments": [{"turn_deg": 0.0}]}|};
         "rejects mixed walk_ms and back_ms"
         >:: assert_error {|{"segments": [{"walk_ms": 100, "back_ms": 100}]}|};
         "rejects walk flag on walk_ms"
         >:: assert_error {|{"segments": [{"walk_ms": 100, "walk": true}]}|};
         "rejects walk flag alone"
         >:: assert_error {|{"segments": [{"walk": true}]}|};
         "rejects mixed turn_deg and pitch"
         >:: assert_error {|{"segments": [{"turn_deg": 45, "pitch": "low"}]}|};
         "rejects bad pitch value"
         >:: assert_error {|{"segments": [{"pitch": "high"}]}|};
         "rejects non-bool walk flag"
         >:: assert_error {|{"segments": [{"turn_deg": 45, "walk": "yes"}]}|};
         "rejects float walk_ms"
         >:: assert_error {|{"segments": [{"walk_ms": 1.5}]}|};
         "rejects segments alongside timed_sticks"
         >:: assert_error
               {|{"segments": [{"walk_ms": 100}],
                  "timed_sticks": [[0, 1, 100]]}|};
         "rejects segments with map"
         >:: assert_error
               {|{"segments": [{"walk_ms": 100}], "map": "poco_path"}|};
       ]

let () = run_test_tt_main suite
