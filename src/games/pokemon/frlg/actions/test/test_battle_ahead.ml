(* Checkpoint_state.battle_ahead: whether a talk must read the party's moves
   first, for a battle later in the checkpoint that cannot read them itself. *)

open OUnit2
open Matchers
open Frlg_actions

let event ?way id kind : Pokemon_engine.Plan.event =
  {
    id;
    kind;
    way;
    why = id;
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let talk = event "talk" Talk
let scene = event "scene" Scene
let battle = event "battle" (Game (Battle { may_lose = false }))
let mart = event ~way:"mart" "mart" (Named_action [])
let setup_battle = event ~way:"setup_battle" "setup" (Named_action [])

let branch then_ else_ =
  event "branch" (Branch { when_ = "use_mail_glitch"; then_; else_ })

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

let ahead ?events expected _ =
  let t = Checkpoint_state.create ?events config ~start:None in
  assert_that (Checkpoint_state.battle_ahead t talk) (equal_to expected)

let () =
  run_test_tt_main
    ("battle_ahead"
    >::: [
           "a talk with no battle after it"
           >:: ahead ~events:[ talk; scene; mart ] false;
           "a battle right after the talk"
           >:: ahead ~events:[ talk; battle ] true;
           "a battle later in the checkpoint"
           >:: ahead ~events:[ talk; scene; mart; battle ] true;
           "a setup_battle after the talk"
           >:: ahead ~events:[ talk; setup_battle ] true;
           "a branch with a battle in one arm, setup_battle in the other"
           >:: ahead ~events:[ talk; branch [ setup_battle ] [ battle ] ] true;
           "a branch with a battle in its second arm only"
           >:: ahead ~events:[ talk; branch [ mart ] [ scene; battle ] ] true;
           "a branch with no battle"
           >:: ahead ~events:[ talk; branch [ mart ] [] ] false;
           "a battle only before the talk"
           >:: ahead ~events:[ battle; talk; mart ] false;
           "events not given: read as before" >:: ahead true;
         ])
