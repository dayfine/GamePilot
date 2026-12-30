module S = Steps
module L = Look
module Failure = Engine_run.Failure

let start_wait_ms = 10_000
let fight_timeout_ms = 120_000.0
let watch_ms = 1000
let miss_wait_ms = 250
let misses_before_recovery = 3
let a_hold_ms = 160
let a_release_ms = 400
let move_hold_ms = 160
let zl_hold_ms = 600
let recovery_ms = 1000
let mash_ms = 40

let never_started =
  Failure.cause "battle_never_started"
    (Printf.sprintf "no battle HUD and no move symbols under ZL within %.0f s"
       (S.seconds (float_of_int start_wait_ms)))

let locked_on steps =
  S.(steps.log)
    "[PLZA] story_battle: no battle HUD; ZL held: the move symbols showed.";
  Ok ()

(* Up to 10 s of reads: the HUD, or move symbols under a 2 s ZL. *)
let rec wait_for_start steps ~start ~waited =
  let look = S.(steps.read_screen) () in
  let start = Option.value start ~default:look.at_ms in
  let late =
    waited >= start_wait_ms || look.at_ms -. start >= float_of_int start_wait_ms
  in
  if look.home_menu then Error S.game_not_running
  else if look.battle then Ok ()
  else if late then Error never_started
  else if Lock_on.zl_until_symbols steps ~hold_ms:Lock_on.hold_ms then
    locked_on steps
  else
    wait_for_start steps ~start:(Some start) ~waited:(waited + Lock_on.hold_ms)

let rank : L.effectiveness -> int = function
  | No_effect -> 0
  | Not_very_effective -> 1
  | Effective -> 2
  | Super_effective -> 3

let move_buttons = [ Wire.X; Wire.Y; Wire.A; Wire.B ]
let move_names = [ "Top"; "Left"; "Right"; "Bottom" ]

(* The most effective move's index, breaking ties round-robin starting at
   [start_at] so equal-effectiveness moves alternate across cooldowns. *)
let best_move ~start_at moves =
  let slots = List.init 4 (fun k -> (start_at + k) mod 4) in
  let pick best i =
    match (best, Option.join (List.nth_opt moves i)) with
    | _, None -> best
    | None, Some s -> Some (i, s)
    | Some (_, b), Some s when rank s > rank b -> Some (i, s)
    | Some _, Some _ -> best
  in
  Option.map fst (List.fold_left pick None slots)

let symbol_text : L.effectiveness option -> string = function
  | Some No_effect -> "No Effect"
  | Some Not_very_effective -> "Not Very Effective"
  | Some Effective -> "Effective"
  | Some Super_effective -> "Super Effective"
  | None -> "(Unable to Detect)"

(* The four moves' symbols, [None] for any not read. *)
let four moves = List.init 4 (fun i -> Option.join (List.nth_opt moves i))
let move_text name s = Printf.sprintf " %s: %s;" name (symbol_text s)

let log_moves steps (look : L.t) =
  S.(steps.log_detail)
    ("[PLZA] story_battle: Move Effectiveness:"
    ^ String.concat "" (List.map2 move_text move_names (four look.moves)))

(* The move in place of the watch's ZL, ZL still held with no release gap
   between consecutive hits; a miss releases ZL via [miss_wait_ms] so N-to-1
   battles still re-acquire the next target. *)
let attack ~last_move steps (look : L.t) =
  log_moves steps look;
  let start_at = (!last_move + 1) mod 4 in
  let buttons =
    match best_move ~start_at look.moves with
    | Some i ->
        last_move := i;
        S.(steps.log)
          ("[PLZA] story_battle: Picking Move: " ^ List.nth move_names i);
        [ Wire.ZL; List.nth move_buttons i ]
    | None ->
        S.(steps.log) "[PLZA] story_battle: No moves available.";
        [ Wire.ZL ]
  in
  [
    Wire.press ~hold_ms:move_hold_ms ~cooldown_ms:0 buttons;
    Wire.press ~hold_ms:(zl_hold_ms - move_hold_ms) ~cooldown_ms:0 [ Wire.ZL ];
  ]

(* The camera turned left while ZL is mashed, for 1 s: the fork's
   lock recovery (the right stick held from the mash's start). *)
let recover steps =
  S.(steps.log) "[PLZA] story_battle: Failed to lock on. Rotating camera...";
  let right_stick = Result.to_option (Wire.stick (-1.) 0.) in
  let tap buttons =
    Wire.press ?right_stick ~hold_ms:mash_ms ~cooldown_ms:0 buttons
  in
  (* 25 taps of 40 ms, ZL on every other one from the first: 1000 ms. *)
  S.(steps.submit_batch)
    (List.init (recovery_ms / mash_ms) (fun i ->
         tap (if i mod 2 = 0 then [ Wire.ZL ] else [])))

(* One attack: ZL held up to 1 s for the symbols, the move replacing that
   hold as they show with no release between ([cancel] with [then]), as the
   fork dispatches it over the running hold; whether a move went. *)
let attempt_one_attack ?(last_move = ref (-1)) steps misses =
  match
    S.(steps.race_then)
      (Wire.press ~hold_ms:watch_ms ~cooldown_ms:0 [ Wire.ZL ])
      L.moves_shown (attack ~last_move steps)
  with
  | Some _ ->
      misses := 0;
      true
  | None ->
      S.wait steps miss_wait_ms;
      incr misses;
      if !misses >= misses_before_recovery then recover steps;
      false

let no_dialogue =
  Failure.cause "battle_failed"
    "fight_story_battle(): no dialogue after the battle within the timeout."

(* The fork reads no loss: its fight runs on through the black fade, the heal
   and the rematch until its 120 s run out. After a loss Urbain heals the lead
   (before any Pokémon Center) or the player is sent to a Pokémon Center;
   neither is followed here. *)
let lost =
  Failure.cause "battle_lost"
    "a black fade with the lead's HP near empty: the lead fainted (before any \
     Pokémon Center, the heal and the rematch follow)"

(* The lead's HP at or under this is evidence of a loss: about 15% of the
   bar (1 HP of 19 reads 0.04, a lead one hit from fainting read 0.11; a bar
   over about 70% reads 0.89). *)
let near_empty_hp = 0.15

let hp_text = function
  | Some hp -> Printf.sprintf "the lead's HP last read %.2f" hp
  | None -> "no HP read for the lead"

let lead_near_empty = function Some hp -> hp <= near_empty_hp | None -> false

let log_lost steps hp =
  S.(steps.log)
    (Printf.sprintf "[PLZA] story_battle: a black fade, %s: the battle is lost."
       (hp_text hp));
  Error lost

let log_cutscene steps hp =
  S.(steps.log)
    (Printf.sprintf
       "[PLZA] story_battle: a black fade, %s: a cutscene, fighting on."
       (hp_text hp))

(* The fight's reads so far: the lead's last HP read, and whether the last
   read was a black fade. *)
type seen = { hp : float option; faded : bool }

(* Each round reads the screen; a dialogue box after an attack ends the
   battle. A black fade with the lead near empty is a loss; with it healthy or
   unread it is a cutscene, fought on as the fork does (a won battle can fade
   into the trainer's line). A win that fades with the lead at 15% or less is
   taken for a loss; a loss whose fade or HP the reads miss takes the heal's
   line for a win, and the next scene fails. Until the first attack, a dialogue
   box or a missed attack gets an A. *)
let try_turn steps ~last_move ~misses ~attacked (look : L.t) =
  if look.story_dialog || not (attempt_one_attack ~last_move steps misses) then (
    if not attacked then
      S.press steps Wire.A ~hold_ms:a_hold_ms ~release_ms:a_release_ms;
    attacked)
  else true

let fight ~allow_loss steps =
  let misses = ref 0 and last_move = ref (-1) in
  let rec go ~deadline ~attacked before =
    let look = S.(steps.read_screen) () in
    let deadline =
      Option.value deadline ~default:(look.at_ms +. fight_timeout_ms)
    in
    let hp = Option.fold ~none:before.hp ~some:Option.some look.lead_hp in
    if look.home_menu then Error S.game_not_running
    else if (not allow_loss) && look.fade_black && lead_near_empty hp then
      log_lost steps hp
    else if look.story_dialog && attacked then (
      S.(steps.log)
        "[PLZA] story_battle: a dialogue box after the attacks: the battle is \
         over.";
      Ok ())
    else if look.at_ms > deadline then Error no_dialogue
    else (
      if look.fade_black && not before.faded then log_cutscene steps hp;
      let attacked = try_turn steps ~last_move ~misses ~attacked look in
      go ~deadline:(Some deadline) ~attacked { hp; faded = look.fade_black })
  in
  go ~deadline:None ~attacked:false { hp = None; faded = false }

let run ?(allow_loss = false) steps =
  Result.bind (wait_for_start steps ~start:None ~waited:0) (fun () ->
      fight ~allow_loss steps)
