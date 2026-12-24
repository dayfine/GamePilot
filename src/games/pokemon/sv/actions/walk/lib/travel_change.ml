module Input = Sv_actions.Story_input
module Walk = Sv_rules.Walk_args
module Ride = Sv_readers.Ride_indicator

type game_steps = {
  walk : Story_walk.game_steps;
  menu : Overworld_menu.game_steps;
  read_ride : unit -> Ride.t option;
  wild_battle : Walk_wild_battle.game_steps;
}

let ( let* ) = Result.bind
let refused_close_limit_ms = 10_000

(* The menu closes with B; a press every 800 ms, as the fork's
   press_Bs_to_back_to_overworld. *)
let close_gap_ms = 800

type outcome = Ready | Talk_started
type tracked = Known of Walk.travel | Maybe_mounted

let after_other_event = function
  | Known travel when Walk.mounted travel -> Maybe_mounted
  | tracked -> tracked

(* What the main menu shows: its ride row, the menu opened and closed again,
   or a dialog box in its place, left on screen. *)
type menu_read = Row of Ride.t option | Dialog

let max_wild_battles = 3

let battle_shown steps () =
  Option.is_some (steps.wild_battle.read_battle_slot ())

(* A wild battle that began as X was pressed is fought as [wild] says, then
   the menu opened again, at most [max_wild_battles] times. *)
let rec read_ride steps ~log ~wild ~battles =
  let* opened =
    Overworld_menu.open_menu_unless_interrupted steps.menu
      ~battle_shown:(battle_shown steps)
  in
  match opened with
  | Dialog_shown -> Ok Dialog
  | Battle_shown when battles >= max_wild_battles ->
      Error
        (steps.menu.failed "menu_failed"
           "a wild battle again each time X opened the main menu.")
  | Battle_shown ->
      log "a wild battle instead of the main menu: ending it first.";
      let* _ =
        Walk_wild_battle.check_interrupt steps.wild_battle ~wild ~ride:false
          ~expect_talk:false ()
      in
      read_ride steps ~log ~wild ~battles:(battles + 1)
  | Menu_opened ->
      let ride = steps.read_ride () in
      let* () =
        Overworld_menu.back_to_overworld steps.menu ~gap_ms:close_gap_ms
      in
      Ok (Row ride)

let ride_name = function Ride.On_foot -> "on foot" | Riding -> "riding"

type need = Plus | No_plus | Talk

(* A dialog box where the menu should open, before a ride: a refusal left on
   screen (Plus at a counter, "can't ride here") as often as a talk. It is
   closed and the menu read once more; a dialog again is a talk. Without
   this, a walk took the refusal for its talk and ended unwalked. *)
let read_ride_closing_dialog steps ~log ~wild ~mounted =
  let* ride = read_ride steps ~log ~wild ~battles:0 in
  match ride with
  | Dialog when mounted ->
      log "a dialog box before the ride: closing it and reading the menu again.";
      let* () =
        Story_walk.mash_until_overworld ~button:Wire.B steps.walk
          ~limit_ms:refused_close_limit_ms
      in
      read_ride steps ~log ~wild ~battles:0
  | read -> Ok read

(* [Plus] when needed to get into [mounted]: the menu shows otherwise, or
   shows neither and the tracked travel ([tracked_mounted]) is otherwise. *)
let needs_plus steps ~log ~wild ~tracked_mounted ~mounted =
  let* ride = read_ride_closing_dialog steps ~log ~wild ~mounted in
  match ride with
  | Dialog ->
      log "a dialog box instead of the main menu: a talk started; no Plus.";
      Ok Talk
  | Row None when tracked_mounted = mounted ->
      log
        "the ride row reads neither on foot nor riding, or the menu closed \
         first: no Plus, as tracked.";
      Ok No_plus
  | Row None ->
      log
        "the ride row reads neither on foot nor riding, or the menu closed \
         first: Plus, as tracked.";
      Ok Plus
  | Row (Some r) when r = Ride.Riding = mounted ->
      log ("the menu shows the player " ^ ride_name r ^ " already: no Plus.");
      Ok No_plus
  | Row (Some _) -> Ok Plus

(* A dialog box right after Plus is the game refusing a ride. *)
let refused (steps : Story_walk.game_steps) =
  if not (steps.read_screen ()).dialog then Ok false
  else
    let* () =
      Story_walk.mash_until_overworld ~button:Wire.B steps
        ~limit_ms:refused_close_limit_ms
    in
    Ok true

let mount steps ~log ~into =
  log ("by " ^ Walk.travel_name into ^ ": Plus.");
  Input.mount steps.walk.submit;
  let* refused = refused steps.walk in
  if not refused then Ok ()
  else (
    log "a dialog after Plus: the game refused the ride here.";
    Error
      (steps.walk.failed "mount_refused"
         "mount refused: the game showed a dialog after Plus instead of \
          mounting (no ride here)."))

(* Plus while on foot after all asks for a ride: a refusal there leaves the
   player on foot, as wanted. *)
let get_off ?release_ms steps ~log line =
  log line;
  Input.dismount ?release_ms steps.walk.submit;
  let* refused = refused steps.walk in
  if refused then log "a dialog after Plus: already on foot; closed it.";
  Ok ()

let after_need ~press = function
  | Talk -> Ok Talk_started
  | No_plus -> Ok Ready
  | Plus -> Result.map (fun () -> Ready) (press ())

let change steps ~log ~wild ~(from : tracked) ~(into : Walk.travel) =
  let mounted = Walk.mounted into in
  match from with
  | Known travel when Walk.mounted travel = mounted -> Ok Ready
  | Known _ | Maybe_mounted ->
      let tracked_mounted =
        match from with Known t -> Walk.mounted t | Maybe_mounted -> true
      in
      let* need = needs_plus steps ~log ~wild ~tracked_mounted ~mounted in
      after_need need ~press:(fun () ->
          if mounted then mount steps ~log ~into
          else get_off steps ~log "by on_foot: Plus.")

let dismount_release_ms = 1500

(* A plan's dismount stands where its plan has the player mounted. *)
let dismount steps ~log =
  let* need =
    needs_plus steps ~log ~wild:(Sv_rules.Walk_args.Fight None)
      ~tracked_mounted:true ~mounted:false
  in
  Result.map ignore
    (after_need need ~press:(fun () ->
         get_off ~release_ms:dismount_release_ms steps ~log "dismount: Plus."))

let unless_talk result ~kept next =
  match result with
  | Ok Ready -> next ()
  | Ok Talk_started -> Ok kept
  | Error e -> Error e

let after_walk change ~walked ~into =
  unless_talk (change ~from:(Known walked) ~into) ~kept:(Known walked)
    (fun () -> Ok (Known into))
