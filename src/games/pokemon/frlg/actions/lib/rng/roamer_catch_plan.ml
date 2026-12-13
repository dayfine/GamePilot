module J = Json_field
module CS = Pokemon_catch.Catch_state

type t = {
  capture : Capture_plan.t;
  catcher : string;
  catcher_level : int;
  trap_move : string;
  chip_move : string;
  status_move : string;
  chip_above : float;
  medicines : string list;
  status_cures : string list;
  from_fly_spot : bool;
  lost_battles : int;
}

type moves = { trap : int; chip : int; status : int }

let default_chip_above_percent = 67
let default_lost_battles = 30
let max_level = 100
let max_percent = 99
let percent = 100.0
let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

let chip_above ~where args =
  let* p =
    if J.has "chip_above_percent" args then
      J.int ~where "chip_above_percent" args
    else Ok default_chip_above_percent
  in
  if p < 1 || p > max_percent then
    J.error "%schip_above_percent %d is not 1..%d" where p max_percent
  else Ok (float_of_int p /. percent)

let catcher_level ~where args =
  let* l = J.int ~where "catcher_level" args in
  if l < 1 || l > max_level then
    J.error "%scatcher_level %d is not 1..%d" where l max_level
  else Ok l

let lost_battles ~where args =
  let* n =
    if J.has "lost_battles" args then J.int ~where "lost_battles" args
    else Ok default_lost_battles
  in
  if n < 0 then J.error "%slost_battles %d is below 0" where n else Ok n

let medicines ~where args =
  match J.find "medicines" args with
  | None -> Ok []
  | Some v -> J.strings (where ^ "medicines") v

let read ~options ~where args =
  let* medicines = medicines ~where args in
  let* status_cures = Catch_medicines.status_cures_of_args ~where args in
  let* lost_battles = lost_battles ~where args in
  let* from_fly_spot = J.bool_or ~where ~default:false "from_fly_spot" args in
  let* chip_above = chip_above ~where args in
  let* status_move = J.string ~where "status_move" args in
  let* chip_move = J.string ~where "chip_move" args in
  let* trap_move = J.string ~where "trap_move" args in
  let* catcher_level = catcher_level ~where args in
  let* catcher = J.string ~where "catcher" args in
  let* species, _ = Static_targets.arg ~options ~where args in
  let+ c = Capture_plan.read ~where args in
  let c = Capture_plan.apply_options options c in
  {
    capture = { c with target = Species species; catches = 1 };
    catcher;
    catcher_level;
    trap_move;
    chip_move;
    status_move;
    chip_above;
    medicines;
    status_cures;
    lost_battles;
    from_fly_spot;
  }

let decode ?(options = Run_options.none) args =
  Action_args.decode ~action:"roamer_catch" (read ~options) args

let slot_of known move =
  let rec find i = function
    | [] -> None
    | m :: _ when m = move -> Some i
    | _ :: rest -> find (i + 1) rest
  in
  find 1 known

let missing known wanted = List.filter (fun m -> slot_of known m = None) wanted

let unknown t known wanted =
  Error
    (Printf.sprintf "the %s knows %s, not %s" t.catcher
       (String.concat ", " known)
       (String.concat ", " (missing known wanted)))

let moves t known =
  let wanted = [ t.trap_move; t.chip_move; t.status_move ] in
  match List.map (slot_of known) wanted with
  | [ Some trap; Some chip; Some status ] -> Ok { trap; chip; status }
  | _ -> unknown t known wanted

(* Each ball takes a turn, and the status and its misses some more. *)
let turns_per_ball = 4
let spare_turns = 10
let catcher_slot = 1

let policy t m : CS.policy =
  {
    status_setter =
      Some { slot = catcher_slot; move_slot = m.status; hp_floor = 0.0 };
    fallback_status_setter = None;
    status_tries = None;
    setup =
      Some
        {
          slot = catcher_slot;
          move_slot = m.trap;
          uses = 1;
          require_status = false;
        };
    heavy_chipper =
      Some
        {
          slot = catcher_slot;
          move_slot = m.chip;
          hp_floor = 0.0;
          foe_hp_floor = t.chip_above;
          require_status = false;
        };
    false_swiper = None;
    wall = None;
    ball_name = t.capture.ball;
    fallback_ball = None;
    max_balls = t.capture.max_balls;
    (* No HP threshold of its own: the chip's floor is the only one, so a
       missed status move is tried again at any HP. *)
    foe_hp_target = 0.0;
    foe_hp_rechip = 0.0;
    reapply_status = true;
    max_turns = (turns_per_ball * t.capture.max_balls) + spare_turns;
    send_in_order = [];
    heal_item = false;
    medicines = t.medicines;
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = t.status_cures;
    chip_plan = None;
  }
