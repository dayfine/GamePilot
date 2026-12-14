type foe_status = Healthy | Asleep | Paralyzed | Other_status

let is_statused = function
  | Healthy -> false
  | Asleep | Paralyzed | Other_status -> true

let default_status_tries = 2
let default_heal_reserve = 2

type t = {
  turn : int;
  active_slot : int;
  active_hp_ratio : float option;
  foe_hp_ratio : float option;
  foe_status : foe_status option;
  active_status : foe_status option;
  balls_thrown : int;
  fainted : int list;
  setup_uses_done : int;
  wall_move_heals_done : int;
  status_uses_done : int;
  status_misses : int;
  fallback_status_uses_done : int;
  fallback_status_misses : int;
  medicines_left : (string * int) list;
  moves_out : (int * int) list;
  moves_blocked : (int * int) list;
  status_blocks : int;
  hp_seen : (int * float) list;
  largest_hit : (int * float) list;
  ko_risk_spent : float;
}

let observed ~turn ~active_slot ~active_hp_ratio ~foe_hp_ratio ~foe_status
    ~balls_thrown =
  {
    turn;
    active_slot;
    active_hp_ratio;
    foe_hp_ratio;
    foe_status;
    active_status = None;
    balls_thrown;
    fainted = [];
    setup_uses_done = 0;
    wall_move_heals_done = 0;
    status_uses_done = 0;
    status_misses = 0;
    fallback_status_uses_done = 0;
    fallback_status_misses = 0;
    medicines_left = [];
    moves_out = [];
    moves_blocked = [];
    status_blocks = 0;
    hp_seen = [];
    largest_hit = [];
    ko_risk_spent = 0.0;
  }

let holds state name =
  Option.value ~default:0 (List.assoc_opt name state.medicines_left) > 0

let is_fainted state slot = List.mem slot state.fainted
let move_out state slot move_slot = List.mem (slot, move_slot) state.moves_out

let move_blocked state slot move_slot =
  slot = state.active_slot && List.mem (slot, move_slot) state.moves_blocked

type setup_config = {
  slot : int;
  move_slot : int;
  uses : int;
  require_status : bool;
}

type role_config = { slot : int; move_slot : int; hp_floor : float }

type heavy_chipper_config = {
  slot : int;
  move_slot : int;
  hp_floor : float;
  foe_hp_floor : float;
  require_status : bool;
}

type false_swipe_config = {
  slot : int;
  move_slot : int;
  require_status : bool;
  hp_floor : float;
}

type wall_config = { slot : int; heal_move_slot : int option; hp_floor : float }

type policy = {
  status_setter : role_config option;
  fallback_status_setter : role_config option;
  status_tries : int option;
  setup : setup_config option;
  heavy_chipper : heavy_chipper_config option;
  false_swiper : false_swipe_config option;
  wall : wall_config option;
  ball_name : string;
  fallback_ball : (int * string) option;
  max_balls : int;
  foe_hp_target : float;
  foe_hp_rechip : float;
  reapply_status : bool;
  max_turns : int;
  send_in_order : int list;
  heal_item : bool;
  medicines : string list;
  status_cures : string list;
  revives : string list;
  heal_reserve : int option;
  lasting_status_move : int option;
  chip_plan : Chip_plan.t option;
}

let default_policy =
  {
    status_setter = None;
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper = None;
    wall = None;
    ball_name = "poke-ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.35;
    reapply_status = false;
    max_turns = 80;
    send_in_order = [];
    heal_item = false;
    medicines = [];
    status_cures = [];
    revives = [];
    heal_reserve = None;
    lasting_status_move = None;
    chip_plan = None;
  }

type command =
  | Use_move of int
  | Switch_to of int
  | Throw_ball of string
  | Heal_active
  | Use_medicine of string
  | Revive of { item : string; slot : int }
  | Use_battle_item of string
  | Run_away
  | Pause_for_user of string

let describe_command = function
  | Use_move slot -> Printf.sprintf "use move %d" slot
  | Switch_to slot -> Printf.sprintf "switch to slot %d" slot
  | Throw_ball name -> Printf.sprintf "throw %s" name
  | Heal_active -> "heal active"
  | Use_medicine name | Use_battle_item name -> "use " ^ name
  | Revive { item; slot } -> Printf.sprintf "use %s on slot %d" item slot
  | Run_away -> "run away"
  | Pause_for_user reason -> Printf.sprintf "pause: %s" reason

let standing_after cmd fainted =
  match cmd with
  | Revive { slot; _ } -> List.filter (( <> ) slot) fainted
  | Use_move _ | Switch_to _ | Throw_ball _ | Heal_active | Use_medicine _
  | Use_battle_item _ | Run_away | Pause_for_user _ ->
      fainted
