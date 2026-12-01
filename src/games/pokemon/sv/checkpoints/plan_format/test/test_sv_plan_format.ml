(* Sv_plan_format: SV's own event kinds read from a plan's args (a walk's legs,
   end and mode; the mash's b_after_a; open_menu), the errors for malformed
   args, and 01.06's plan file decoded into its events. No fakes: the args are
   JSON literals and the plan is the program's own file. *)

open OUnit2
open Matchers

(* Re-declared so [ppx_deriving] prints them and [ppx_test_matcher] derives
   [match_walk]. *)
type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
[@@deriving show]

type mode = Sv_rules.Walk_args.mode = Directional | Directional_spam_a
[@@deriving show]

type until = Sv_rules.Walk_args.until = Dialog of mode [@@deriving show]

type walk = Sv_rules.Walk_args.t = { legs : leg list; until : until option }
[@@deriving test_matcher, show]

type action = Sv_rules.Action.t =
  | Opening_movie
  | Walk of walk
  | Mash_until_overworld of { b_after_a : bool }
  | Open_menu
[@@deriving show]

let where = "f: checkpoint.events[1].args."

let decode kind args =
  match Sv_plan_format.action_of_plan ~game:"sv" kind with
  | None -> Error (kind ^ " is not an SV event kind")
  | Some read -> (
      match Yojson.Safe.from_string args with
      | `Assoc fields -> read ~where fields
      | _ -> Error "args are not an object")

let decodes_to kind args expected _ =
  assert_that (decode kind args)
    (is_ok_and_holds (equal_to ~printer:show_action expected))

let refused kind args message _ =
  assert_that (decode kind args)
    (is_error_and_holds (equal_to ~printer:Fun.id (where ^ message)))

let walk_of = function Walk walk -> Some walk | _ -> None

let nemona_walk _ =
  assert_that
    (decode "walk"
       {|{"legs": [[146.86, 3200], [99.3, 4800], [58.05, 0]],
          "end": "dialog", "mode": "directional_spam_a"}|})
    (is_ok_and_holds
       (matching walk_of
          (match_walk
             ~legs:
               (equal_to ~printer:[%show: leg list]
                  [
                    { angle_deg = 146.86; walk_ms = 3200 };
                    { angle_deg = 99.3; walk_ms = 4800 };
                    { angle_deg = 58.05; walk_ms = 0 };
                  ])
             ~until:
               (is_some_and
                  (equal_to ~printer:show_until (Dialog Directional_spam_a))))))

let decode_cases =
  [
    "01.04's walk: decimal headings, the end with A mashed" >:: nemona_walk;
    "a whole-degree heading"
    >:: decodes_to "walk" {|{"legs": [[90, 500]]}|}
          (Walk { legs = [ { angle_deg = 90.; walk_ms = 500 } ]; until = None });
    "the end with no mode: the stick only"
    >:: decodes_to "walk" {|{"legs": [[242.54, 7000]], "end": "dialog"}|}
          (Walk
             {
               legs = [ { angle_deg = 242.54; walk_ms = 7000 } ];
               until = Some (Dialog Directional);
             });
    "the mode named"
    >:: decodes_to "walk"
          {|{"legs": [[0, 0]], "end": "dialog", "mode": "directional"}|}
          (Walk
             {
               legs = [ { angle_deg = 0.; walk_ms = 0 } ];
               until = Some (Dialog Directional);
             });
    "a mode with no end"
    >:: refused "walk" {|{"legs": [[0, 0]], "mode": "directional"}|}
          "mode needs an \"end\".";
    "an end other than a dialog"
    >:: refused "walk" {|{"legs": [[0, 0]], "end": "fade_white"}|}
          "end must be \"dialog\".";
    "an unknown mode"
    >:: refused "walk" {|{"legs": [[0, 0]], "end": "dialog", "mode": "run"}|}
          "mode must be \"directional\" or \"directional_spam_a\".";
    "a leg without its time"
    >:: refused "walk" {|{"legs": [[146.86]]}|}
          "legs[0] is not [angle degrees, walk ms].";
    "no legs" >:: refused "walk" {|{"end": "dialog"}|} "legs is missing.";
    "the mash: A only by default"
    >:: decodes_to "mash_until_overworld" {|{}|}
          (Mash_until_overworld { b_after_a = false });
    "the mash: B after A"
    >:: decodes_to "mash_until_overworld" {|{"b_after_a": true}|}
          (Mash_until_overworld { b_after_a = true });
    "open_menu" >:: decodes_to "open_menu" {|{}|} Open_menu;
  ]

(* What an event of a decoded plan does, for comparing a plan's events whole. *)
type step = Saved | Own of action | Other [@@deriving show]

let step (event : Sv_engine.Plan.event) =
  match event.kind with
  | Save -> Saved
  | Game action -> Own action
  | Talk | Answer _ | Scene | Named_action _ -> Other

let catch_tutorial_plan _ =
  let plan =
    Sv_engine.Plan_decode.load
      "../../../programs/autostory/plans/01.06-catch-tutorial.plan.json"
  in
  assert_that
    (Result.map
       (fun (p : Sv_engine.Plan.t) -> List.map step p.checkpoint.events)
       plan)
    (is_ok_and_holds
       (equal_to ~printer:[%show: step list]
          [
            Saved;
            Own
              (Walk
                 {
                   legs =
                     [
                       { angle_deg = 268.33; walk_ms = 2500 };
                       { angle_deg = 311.87; walk_ms = 3900 };
                       { angle_deg = 337.08; walk_ms = 12000 };
                       { angle_deg = 282.65; walk_ms = 3500 };
                       { angle_deg = 346.82; walk_ms = 0 };
                     ];
                   until = Some (Dialog Directional);
                 });
            Own (Mash_until_overworld { b_after_a = true });
            Own Open_menu;
          ]))

let () =
  run_test_tt_main
    ("SV plan format"
    >::: decode_cases
         @ [ "01.06's plan: save, walk, mash, menu" >:: catch_tutorial_plan ])
