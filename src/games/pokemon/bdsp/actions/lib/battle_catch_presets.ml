module CS = Pokemon_catch.Catch_state

type party_slots = {
  status_setter : int;
  status_move : int;
  false_swiper : int;
  false_swipe_move : int;
  wall : int;
  wall_heal_move : int option;
  send_in_order : int list;
}

let default_ball_name = "Luxury Ball"
let default_max_balls = 60
let default_max_turns = 80
let default_hp_floor = 0.40
let default_foe_target = 0.15
let kyogre_rechip = 0.35
let groudon_rechip = 0.40

let build_policy ~ball_name ~max_balls ~max_turns ~foe_hp_rechip ~heavy_chipper
    (s : party_slots) : CS.policy =
  let f = default_hp_floor in
  {
    status_setter =
      Some { slot = s.status_setter; move_slot = s.status_move; hp_floor = f };
    setup = None;
    heavy_chipper;
    false_swiper =
      Some
        {
          slot = s.false_swiper;
          move_slot = s.false_swipe_move;
          require_status = true;
          hp_floor = f;
        };
    wall =
      Some { slot = s.wall; heal_move_slot = s.wall_heal_move; hp_floor = f };
    ball_name;
    fallback_ball = None;
    max_balls;
    foe_hp_target = default_foe_target;
    foe_hp_rechip;
    reapply_status = true;
    max_turns;
    send_in_order = s.send_in_order;
    fallback_status_setter = None;
    status_tries = Some CS.default_status_tries;
    heal_item = true;
    medicines = [];
    heal_reserve = Some CS.default_heal_reserve;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
  }

let kyogre_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    ?heavy_chipper slots =
  build_policy ~ball_name ~max_balls ~max_turns ~foe_hp_rechip:kyogre_rechip
    ~heavy_chipper slots

let groudon_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    ?heavy_chipper slots =
  build_policy ~ball_name ~max_balls ~max_turns ~foe_hp_rechip:groudon_rechip
    ~heavy_chipper slots
