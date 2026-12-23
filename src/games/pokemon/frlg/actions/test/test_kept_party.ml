(* Checkpoint_state's kept party: the members with their moves as the party
   stood at the checkpoint's start, which a walk's trainer battles take their
   moves from until an event may change the party. *)

open OUnit2
open Matchers
open Frlg_actions

let member slot species moves : Room_policy.member =
  { slot; species; level = Some 50; moves = Some moves }

let kept =
  [
    member 1 "blastoise" [ "waterfall"; "strength"; "surf"; "blizzard" ];
    member 2 "scyther" [ "false-swipe"; "pursuit"; "focus-energy"; "agility" ];
  ]

let slots = [%show: int list]
let slots_of = List.map (fun (m : Room_policy.member) -> m.slot)

let config : Checkpoint_state.config =
  {
    world = Frlg_overworld_fixtures.Frlg_world.pallet;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = None;
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id = None;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

let state ?kept_party () =
  Checkpoint_state.create ?kept_party config ~start:None

let kept_slots (t : Checkpoint_state.t) = slots_of t.kept_party
let is_slots expected = equal_to ~printer:slots expected

let test_kept_from_start _ =
  assert_that (kept_slots (state ~kept_party:kept ())) (is_slots [ 1; 2 ])

let test_none_by_default _ = assert_that (state ()).kept_party is_empty

(* The event's own read, before it changes anything, still has the kept
   members. *)
let test_kept_during_changing_event _ =
  let t = state ~kept_party:kept () in
  let seen = Checkpoint_state.changing_party t (fun () -> kept_slots t) in
  assert_that seen (is_slots [ 1; 2 ])

let test_moves_read_forgotten_before_changing_event _ =
  let t = state ~kept_party:kept () in
  t.party_moves <- Some kept;
  let seen = Checkpoint_state.changing_party t (fun () -> t.party_moves) in
  assert_that seen is_none

let test_dropped_after_changing_event _ =
  let t = state ~kept_party:kept () in
  Checkpoint_state.changing_party t ignore;
  assert_that t.kept_party is_empty

let test_moves_read_in_changing_event_kept_after _ =
  let t = state ~kept_party:kept () in
  Checkpoint_state.changing_party t (fun () -> t.party_moves <- Some kept);
  assert_that
    (Option.map slots_of t.party_moves)
    (is_some_and (is_slots [ 1; 2 ]))

let test_dropped_when_moves_forgotten _ =
  let t = state ~kept_party:kept () in
  Checkpoint_state.forget_party_moves t;
  assert_that t.kept_party is_empty

let () =
  run_test_tt_main
    ("kept_party"
    >::: [
           "kept from the start" >:: test_kept_from_start;
           "none by default" >:: test_none_by_default;
           "kept during a changing event" >:: test_kept_during_changing_event;
           "moves read forgotten before a changing event"
           >:: test_moves_read_forgotten_before_changing_event;
           "dropped after a changing event"
           >:: test_dropped_after_changing_event;
           "moves read in a changing event kept after it"
           >:: test_moves_read_in_changing_event_kept_after;
           "dropped when the moves are forgotten"
           >:: test_dropped_when_moves_forgotten;
         ])
