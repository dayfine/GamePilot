module J = Json_field
module CS = Pokemon_catch.Catch_state

type mode = Catch | Bank | Chip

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
  mode : mode;
  x_accuracy : int;
  taunt_move : string option;
  saved_sleep : int;
}

type moves = { trap : int; chip : int; status : int; taunt : int option }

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

let mode ~where args =
  let* m = J.string_opt ~where "mode" args in
  match m with
  | None | Some "catch" -> Ok Catch
  | Some "bank" -> Ok Bank
  | Some "chip" -> Ok Chip
  | Some other -> J.error "%smode %S is not catch, bank or chip" where other

(* An optional count, 0 when absent. *)
let count ~where key args =
  let* n = if J.has key args then J.int ~where key args else Ok 0 in
  if n < 0 then J.error "%s%s %d is below 0" where key n else Ok n

let medicines ~where args =
  match J.find "medicines" args with
  | None -> Ok []
  | Some v -> J.strings (where ^ "medicines") v

let read ~options ~where args =
  let* mode = mode ~where args in
  let* x_accuracy = count ~where "x_accuracy" args in
  let* taunt_move = J.string_opt ~where "taunt_move" args in
  let* saved_sleep = count ~where "saved_sleep" args in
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
    mode;
    x_accuracy;
    taunt_move;
    saved_sleep;
  }

let banks args =
  match J.find "mode" args with
  | Some (`String ("bank" | "chip")) -> true
  | _ -> false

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
  let taunts = Option.to_list t.taunt_move in
  match (List.map (slot_of known) wanted, List.map (slot_of known) taunts) with
  | [ Some trap; Some chip; Some status ], [] ->
      Ok { trap; chip; status; taunt = None }
  | [ Some trap; Some chip; Some status ], [ Some taunt ] ->
      Ok { trap; chip; status; taunt = Some taunt }
  | _ -> unknown t known (wanted @ taunts)

(* Each ball takes a turn, and the status and its misses some more. *)
let turns_per_ball = 4
let spare_turns = 10
let catcher_slot = 1

(* A chip only chips: no trap, so the untrapped roamer runs on its first turn
   (AI_Roaming) and cannot Roar, and no status. *)
let status_setter t m : CS.role_config option =
  if t.mode = Chip then None
  else Some { slot = catcher_slot; move_slot = m.status; hp_floor = 0.0 }

(* The trap move, used once, and only by a catch. Untrapped, the roamer runs
   on its first awake turn (AI_Roaming) and never Roars: a chip or bank that
   misses is hunted again, with no reload. *)
let trap t m : CS.setup_config option =
  if t.mode <> Catch then None
  else
    Some
      {
        slot = catcher_slot;
        move_slot = m.trap;
        uses = 1;
        require_status = false;
      }

(* The chip, only while the foe's HP is above [chip_above]. *)
let chip t m : CS.heavy_chipper_config =
  {
    slot = catcher_slot;
    move_slot = m.chip;
    hp_floor = 0.0;
    foe_hp_floor = t.chip_above;
    require_status = false;
  }

let policy t m : CS.policy =
  {
    CS.default_policy with
    status_setter = status_setter t m;
    setup = trap t m;
    heavy_chipper = Some (chip t m);
    ball_name = t.capture.ball;
    max_balls = t.capture.max_balls;
    (* No HP threshold of its own: the chip's floor is the only one, so a
       missed status move is tried again at any HP. *)
    foe_hp_target = 0.0;
    foe_hp_rechip = 0.0;
    reapply_status = true;
    max_turns = (turns_per_ball * t.capture.max_balls) + spare_turns;
    medicines = t.medicines;
    status_cures = t.status_cures;
  }

let banked t (s : CS.t) =
  s.foe_status = Some CS.Asleep
  && Option.fold ~none:false ~some:(fun hp -> hp <= t.chip_above) s.foe_hp_ratio

(* A bank throws no ball: where the policy would, the foe is not asleep (a
   status the status move cannot cover) or its HP did not read. *)
let bank_decide t policy (s : CS.t) =
  if banked t s then CS.Run_away
  else
    match Pokemon_catch.Catch_policy.decide policy s with
    | CS.Throw_ball _ ->
        CS.Pause_for_user
          "bank: the roamer is not asleep with its HP read low, and no move is \
           left for it"
    | cmd -> cmd

(* A chip throws no ball either: where the policy would, the HP already reads
   at or below [chip_above], and we run. *)
let chip_decide policy (s : CS.t) =
  match Pokemon_catch.Catch_policy.decide policy s with
  | CS.Throw_ball _ -> CS.Run_away
  | cmd -> cmd

(* Each X Accuracy raises the catcher's accuracy a stage (pokefirered's
   sAccuracyStageRatios: two stages take a 60% move to 99%), so a status move
   that would miss, leaving the roamer awake to Roar, lands. They go where the
   first balls would: the roamer trapped and asleep, with no awake turn
   spent. *)
let x_accuracy_item = "x-accuracy"

(* Awake and trapped, each turn is the roamer's chance to Roar: Hypnosis comes
   before a cure or a heal, which then wait for its sleep, unless our HP is
   below [critical_hp]. *)
let critical_hp = 0.25

let sleep_first (policy : CS.policy) (s : CS.t) cmd =
  match (cmd, policy.status_setter, s.foe_status, s.active_hp_ratio) with
  | CS.Use_medicine _, Some setter, Some CS.Healthy, Some hp
    when hp > critical_hp ->
      CS.Use_move setter.move_slot
  | _ -> cmd

(* The Taunt due now, while its user can use it. *)
let taunt_due taunts moves (s : CS.t) =
  let due = Taunt_turns.due taunts s in
  match moves.taunt with
  | Some m
    when due
         && (not (CS.move_out s catcher_slot m))
         && not (CS.move_blocked s catcher_slot m) ->
      Some m
  | Some _ | None -> None

let catch_decide ~taunts ~boosts moves policy s =
  let taunt = taunt_due taunts moves s in
  match (Pokemon_catch.Catch_policy.decide policy s, taunt) with
  | CS.Throw_ball _, Some m -> CS.Use_move m
  | CS.Throw_ball _, None when !boosts > 0 ->
      decr boosts;
      CS.Use_battle_item x_accuracy_item
  | cmd, _ -> sleep_first policy s cmd

let decide t moves policy =
  let boosts = ref t.x_accuracy in
  let taunts = Taunt_turns.start ~saved_sleep:t.saved_sleep in
  fun s ->
    match t.mode with
    | Catch -> catch_decide ~taunts ~boosts moves policy s
    | Bank -> bank_decide t policy s
    | Chip -> chip_decide policy s
