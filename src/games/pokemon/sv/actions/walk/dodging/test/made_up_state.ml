(* A dodging walk's state and batch, made up. *)
open Made_up_walk
module Walk = Sv_dodging.Dodge_walk
module Batch_turn = Sv_dodging.Batch_turn
module Known = Sv_dodging.Known_on_plane
module Line = Sv_avoid.Line_place
module Wall = Sv_avoid.Wall_turn

let moves = [ ahead 10_000 ]

(* A walk that knows this; its last frame asked for [want]. *)
let walking ?(moves = moves) ?(want = 0.) known : Walk.state =
  let parts, _ = Sv_dodging.Walk_stands.runs_then_stands moves in
  {
    known;
    ground = Sv_dodging.Dodge_ground.start;
    wall = Wall.start;
    turn = Batch_turn.wants Batch_turn.start want;
    stretch = Sv_dodging.Stretch_progress.start parts ~ends_facing:0.;
    way = None;
    battles = 0;
  }

(* It asks for 45 degrees, away from a Pokémon a little to the left. *)
let dodging = walking (Known_after_a_run.after_two_seconds ~side:(-0.2) ())

let held deg (walk : Walk.state) =
  { walk with turn = Batch_turn.by walk.turn ~deg }

(* After this long with every stick so turned, no ground known. *)
let ran ?(deg = 0.) ms =
  let turned = Sv_dodging.Stick_turns.turned_moves deg moves in
  let estimate = sent ~from_ms:0. turned standing in
  Known.start Sv_motion.Loop_delays.on_console (Line.start ~length:9.9)
    ~ground:[] ~at_ms:0.
  |> Known.moved_on estimate ~to_ms:ms ~stick:(0., 1.) ~deg

(* Its sticks went out at 0. *)
let batch : Walk.batch =
  {
    began_ms = 0.;
    moves;
    sent = moves;
    hold_ms = 10_000;
    plan_before = (ran 0.).plan;
    ground_before = Sv_dodging.Dodge_ground.start;
  }

(* Pressed against a rock for 1.2 s, and turning from it. *)
let from_a_rock =
  let look wall t_ms =
    Wall.look wall Sv_rules.Route_legs.nothing_beside ~restarted:0. ~t_ms
      ~camera_turns:false Own Made_up_ground.stands
  in
  List.fold_left look Wall.start [ 0.; 400.; 800.; 1_200. ]
