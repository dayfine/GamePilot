module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input
open Walk_and_talk_steps

let blind steps moves =
  match Input.stick_move_presses ~release_ms:0 moves with
  | Error why -> Error (Engine_run.Failure.cause "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok presses -> Ok (steps.submit presses)

(* A dialog shown for less is a wrong reading: stopping for it would let the
   stick go. *)
let dialog_ms = 300.
let battle_at at_ms = Dodge_sticks.Battle { at_ms; heading_deg = None }

(* Off the overworld only a person's grey box is one: a wild battle's opening
   fades to black, which reads as the teal box printing. *)
let dialog_up (s : screen) = s.dialog <> No_dialog && (s.overworld || s.grey_box)

(* The battle menu or a dialog that stays stops the race, cut at the first frame
   off the overworld before it; so does [turn], asked on overworld frames alone.
   [heading] keeps the camera's, for a battle that turns it. *)
let race_dodge steps ~heading cs ~started ~turn ~keep : Dodge_sticks.stop option
    =
  let gone_at = ref None and dialog_at = ref None and stopped = ref None in
  let stop ({ screen; t_ms; battle_slot } : raced_frame) seen =
    let first_gone = Option.value ~default:t_ms !gone_at in
    let dialog = dialog_up screen in
    let since = Option.value ~default:t_ms !dialog_at in
    dialog_at := if dialog then Some since else None;
    if Option.is_some battle_slot || (dialog && t_ms -. since >= dialog_ms) then
      stopped := Some (battle_at first_gone)
    else if dialog || not screen.overworld then gone_at := Some first_gone
    else (
      gone_at := None;
      Option.iter
        (fun n -> heading := Some (Camera_turn.heading_of_north_angle n))
        screen.north;
      if turn ~t_ms seen then stopped := Some (Dodge_sticks.Turn t_ms));
    Option.is_some !stopped
  in
  let on_a_turn keep () =
    match !stopped with
    | Some (Dodge_sticks.Turn _) -> keep ()
    | Some (Battle _ | Stalled _) | None -> false
  in
  let keep = Option.map on_a_turn keep in
  let (_ : bool) = steps.race_dodging cs ~started ~stop ~keep in
  !stopped

(* After a wild battle the camera is turned back, where the walk's [wild] turns
   it back. *)
let turned_back (s : Timed_sticks.game_steps) heading () =
  Result.bind (s.check_interrupt ()) (fun (intr : Map_walk.interrupt) ->
      match intr with
      | Battle_over ->
          Timed_sticks.turn_back s !heading |> Result.map (fun () -> intr)
      | Continue | Talk_started | Battle_started -> Ok intr)

(* The two re-aims are for a followed landmark and for waypoint key frames; a
   walk that only dodges has neither, so nothing calls them. *)
let dodge_steps steps ~no_dialog (s : Timed_sticks.game_steps) :
    Dodge_sticks.game_steps =
  let heading = ref None in
  let check_interrupt = turned_back s heading in
  {
    race = race_dodge steps ~heading;
    check_interrupt =
      (if no_dialog then Timed_sticks.no_talk ~failed:s.failed check_interrupt
       else check_interrupt);
    reaim_after_flee = (fun _ -> Ok ());
    reaim_keyframe = (fun _ ~turned:_ ~at_ms:_ -> Ok ());
    now = s.now;
    failed = s.failed;
    log = s.log;
  }

(* How far down the camera looks on the recorded walks, until the player's pack
   tells it. *)
let usual_tilt = 24.

let planned : Planned_dodge.leg =
  { tilt = usual_tilt; room = Free_way.not_measured }

(* On foot a walk that would flee a wild battle, or end at one, always dodges the
   Pokémon in view. A ride runs over what it meets, and a walk that fights wants
   its battle. *)
let dodges ~by ~(wild : Walk.wild) =
  match wild with
  | Flee | Flee_and_go | Abort -> not (Walk.mounted by)
  | Fight _ -> false

let dodging ?source steps ~name ~by ~until ~wild ~no_dialog moves =
  let timed = timed_sticks_steps steps ~name ~by ~until ~wild in
  Dodge_sticks.play ~planned ?source (dodge_steps steps ~no_dialog timed) moves

let play steps ~name ~by ~until ~wild ~no_dialog ~dodge_pokemon moves =
  match (wild : Walk.wild) with
  | Fight None -> blind steps moves
  | (Flee | Flee_and_go | Abort) when dodge_pokemon || dodges ~by ~wild ->
      dodging steps ~name ~by ~until ~wild ~no_dialog moves
  | Fight (Some _) | Flee | Flee_and_go | Abort ->
      Timed_sticks.play ~no_dialog
        (timed_sticks_steps steps ~name ~by ~until ~wild)
        moves

let asking steps ~name ~wild source moves =
  dodging ~source steps ~name ~by:Walk.On_foot ~until:None ~wild
    ~no_dialog:false moves

let ahead (x, y) ~ms : Walk.stick_move =
  { x; y; right_stick = (0., 0.); hold_ms = ms; jump = false; dash = false }

let push_dodging steps ~name ~by ~until ~wild =
  let push ~stick ~ms =
    dodging steps ~name ~by ~until ~wild ~no_dialog:false [ ahead stick ~ms ]
  in
  if dodges ~by ~wild then Some push else None
