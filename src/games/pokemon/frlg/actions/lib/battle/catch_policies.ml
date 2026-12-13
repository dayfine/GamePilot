module CS = Pokemon_catch.Catch_state

type phase1_slots = {
  sleeper_slot : int;
  spore_move : int;
  swiper_slot : int;
  false_swipe_move : int;
  wall_slot : int option;
  send_in_order : int list;
}

type phase2_slots = {
  catcher_slot : int;
  spore_move : int;
  false_swipe_move : int;
  send_in_order : int list;
}

type bag = {
  medicines : string list;
  status_cures : string list;
  revives : string list;
}

let no_bag = { medicines = []; status_cures = []; revives = [] }
let default_ball_name = "ultra-ball"
let default_max_balls = 60
let default_max_turns = 80

(* A long catch heals, re-chips and re-statuses between balls: give each ball
   room for that, so the ball budget, not the turn cap, ends a catch. *)
let turns_per_ball = 3
let default_hp_floor = 0.35
let default_foe_hp_target = 0.15
let default_foe_hp_rechip = 0.25

let default_phase1_slots : phase1_slots =
  {
    sleeper_slot = 1;
    spore_move = 1;
    swiper_slot = 2;
    false_swipe_move = 1;
    wall_slot = None;
    send_in_order = [ 1; 2; 3; 4; 5 ];
  }

let default_phase2_slots : phase2_slots =
  {
    catcher_slot = 1;
    spore_move = 1;
    false_swipe_move = 2;
    send_in_order = [ 1; 2; 3; 4 ];
  }

let build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot ~spore_move
    ~swiper_slot ~false_swipe_move ~wall ~send_in_order : CS.policy =
  let hp_floor = default_hp_floor in
  let max_turns = max max_turns (turns_per_ball * max_balls) in
  {
    status_setter =
      Some { slot = sleeper_slot; move_slot = spore_move; hp_floor };
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some
        {
          slot = swiper_slot;
          move_slot = false_swipe_move;
          require_status = true;
          hp_floor;
        };
    wall;
    ball_name;
    fallback_ball = None;
    max_balls;
    foe_hp_target = default_foe_hp_target;
    foe_hp_rechip = default_foe_hp_rechip;
    reapply_status = true;
    fallback_status_setter = None;
    status_tries = None;
    max_turns;
    send_in_order;
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
  }

let phase1_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    ?(bag = no_bag) (s : phase1_slots) : CS.policy =
  let wall =
    Option.map
      (fun slot : CS.wall_config ->
        { slot; heal_move_slot = None; hp_floor = default_hp_floor })
      s.wall_slot
  in
  {
    (build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:s.sleeper_slot
       ~spore_move:s.spore_move ~swiper_slot:s.swiper_slot
       ~false_swipe_move:s.false_swipe_move ~wall ~send_in_order:s.send_in_order)
    with
    medicines = bag.medicines;
    revives = bag.revives;
    status_cures = bag.status_cures;
  }

let phase2_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    (slots : phase2_slots) : CS.policy =
  build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:slots.catcher_slot
    ~spore_move:slots.spore_move ~swiper_slot:slots.catcher_slot
    ~false_swipe_move:slots.false_swipe_move ~wall:None
    ~send_in_order:slots.send_in_order

(* Spore from slot 1, move 1, then balls: no False Swipe, no HP target. *)
let spore_ball_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns) () :
    CS.policy =
  {
    (build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:1 ~spore_move:1
       ~swiper_slot:1 ~false_swipe_move:1 ~wall:None
       ~send_in_order:default_phase1_slots.send_in_order)
    with
    false_swiper = None;
    foe_hp_target = 1.0;
    foe_hp_rechip = 1.0;
  }
