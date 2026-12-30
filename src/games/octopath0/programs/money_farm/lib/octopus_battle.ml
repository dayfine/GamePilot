module Turn = Octopath0_actions.Battle_turn
module Screen = Octopath0_readers.Battle_screen
module Words = Octopath0_readers.Battle_words
module Place = Octopath0_readers.Party_place

type ending = Paid | Given_up of Reset_rule.reason
type t = { ending : ending; fallen : int }

let ( let* ) = Result.bind

(* How far the money and the escape are. *)
type phase =
  | Before_money
  | Money_asked  (** 收錢 was used; its message is still to come. *)
  | Money_taken
  | Escaping  (** 脫逃 was chosen; its message is still to come. *)

(* What a frame says that the battle must react to. *)
type event = Said of Words.message | Turn_open | Many_down

type timing = {
  event_ms : int;  (** the next turn or message *)
  actor_ms : int;  (** the acting member's name showing *)
  done_ms : int;  (** a list closing after a move *)
  settle_ms : int;  (** between two reads of who is down *)
}

let timing =
  { event_ms = 45_000; actor_ms = 1500; done_ms = 3000; settle_ms = 700 }

let most_moves = 60
let fallen (s : Screen.t) = match s.panel with Some p -> p.fallen | None -> []
let many_down s = List.length (fallen s) > Reset_rule.most_down

(* [heard] is the message already handled, which may still show. *)
let event ~heard (s : Screen.t) =
  match s.words.message with
  | Some m when heard <> Some m -> Some (Said m)
  | Some _ -> None
  | None when many_down s -> Some Many_down
  | None when Turn.list_open s -> Some Turn_open
  | None -> None

(* The turn's screen, once the acting member's name shows on it. A skill's
   sparks can look like the hand for a frame, so a list with no name counts only
   while it stays open; a message ends the wait, for {!play} to hear. *)
let turn_screen (steps : Turn.game_steps) =
  let named (s : Screen.t) = Turn.list_open s && s.words.actor <> None in
  let settled (s : Screen.t) = named s || s.words.message <> None in
  let rec still_open looks =
    steps.wait timing.settle_ms;
    match Octopath0_actions.Game_screen.now steps with
    | Some s when Turn.list_open s ->
        if looks = 0 then Some s else still_open (looks - 1)
    | Some _ | None -> None
  in
  match steps.await ~timeout_ms:timing.actor_ms settled with
  | Some s when named s -> Some s
  | Some _ -> None
  | None -> still_open 1

let reset_reason ~(party : Farm_party.t) phase s =
  let down = fallen s in
  let collector_down =
    List.exists (fun (p : Place.t) -> p.row = (party Collector).home.row) down
  in
  let collecting : Reset_rule.collecting =
    match phase with
    | Before_money -> Not_moved { down = collector_down }
    | Money_asked -> Failed
    | Money_taken | Escaping -> Paid
  in
  Reset_rule.reason collecting ~down:(List.length down)

(* The move, and the phase it leaves: 收錢 counts as asked only when its target
   was confirmed. *)
let do_move (steps : Turn.game_steps) phase move =
  let defend () = Result.map (fun () -> phase) (Turn.choose steps Defend) in
  match (move : Octopus_tactics.move) with
  | Bring_reserve -> Result.map (fun () -> phase) (Turn.bring_reserve steps)
  | Escape -> Result.map (fun () -> Escaping) (Turn.choose steps Escape)
  | Defend -> defend ()
  | Use skill -> (
      let* use = Turn.use_skill steps skill in
      match use with
      | Used when Octopus_tactics.takes_money move -> Ok Money_asked
      | Used -> Ok phase
      | Not_usable why ->
          steps.log (Printf.sprintf "%s: %s; defending." skill.name why);
          defend ())

(* The move took effect: the list closed, or the partner's name shows. *)
let await_done (steps : Turn.game_steps) move ~actor =
  let changed (s : Screen.t) =
    match (move : Octopus_tactics.move) with
    | Bring_reserve -> s.words.actor <> None && s.words.actor <> actor
    | Use _ | Escape | Defend -> s.cursor = None
  in
  ignore (steps.await ~timeout_ms:timing.done_ms changed : Screen.t option)

let take_turn ~party (steps : Turn.game_steps) phase (s : Screen.t) =
  let actor = s.words.actor in
  let acting_row = Option.bind s.panel (fun p -> p.acting_row) in
  let paid =
    match phase with
    | Before_money | Money_asked -> false
    | Money_taken | Escaping -> true
  in
  let move =
    Octopus_tactics.move ~party ~paid ~fallen:(fallen s)
      ~acting_row:(Option.value ~default:0 acting_row)
      (Option.bind actor (Farm_party.role_of party))
  in
  steps.log
    (Printf.sprintf "Battle: %s, %s."
       (Option.fold ~none:"unknown member"
          ~some:(fun (who : Octopath0_readers.Character.t) -> who.name)
          actor)
       (Octopus_tactics.text move));
  let* phase = do_move steps phase move in
  await_done steps move ~actor;
  Ok phase

type progress = {
  phase : phase;
  heard : Words.message option;
  down : int;  (** the members last seen down *)
  moves : int;  (** the moves left *)
  prodded : bool;  (** A was pressed because nothing happened *)
}

let on_message now (m : Words.message) =
  let phase =
    match (m, now.phase) with
    | Money_received, Money_asked -> Money_taken
    | Escape_failed, Escaping -> Money_taken
    | _, phase -> phase
  in
  { now with phase; heard = Some m }

(* Nothing to react to: a target may still wait for its A; or the escape's
   message went by unseen, which the walk back then finds out. *)
let on_silence (steps : Turn.game_steps) now =
  let over =
    now.phase = Escaping
    && Option.fold ~none:false
         ~some:(fun (s : Screen.t) -> s.panel = None)
         (Octopath0_actions.Game_screen.now steps)
  in
  if over then Ok None
  else if now.prodded then Error "no turn opens in the battle"
  else (
    steps.press Wire.A;
    Ok (Some { now with prodded = true }))

let rec play ~party (steps : Turn.game_steps) now =
  let reacts s = event ~heard:now.heard s <> None in
  let next = steps.await ~timeout_ms:timing.event_ms reacts in
  match (next, Option.bind next (event ~heard:now.heard)) with
  | _ when now.moves = 0 -> Error "the battle does not end"
  | Some _, Some (Said Escaped) -> Ok { ending = Paid; fallen = now.down }
  | Some _, Some (Said m) -> play ~party steps (on_message now m)
  | Some _, Some Turn_open -> (
      match turn_screen steps with
      | Some s -> on_turn ~party steps now s
      | None -> play ~party steps { now with moves = now.moves - 1 })
  | Some _, Some Many_down -> on_many_down ~party steps now
  | _ -> (
      let* still = on_silence steps now in
      match still with
      | Some now -> play ~party steps now
      | None -> Ok { ending = Paid; fallen = now.down })

and on_turn ~party steps now s =
  let down = List.length (fallen s) in
  match reset_reason ~party now.phase s with
  | Some reason -> Ok { ending = Given_up reason; fallen = down }
  | None ->
      let* phase = take_turn ~party steps now.phase s in
      let moves = now.moves - 1 in
      play ~party steps { phase; heard = None; down; moves; prodded = false }

(* Read once more: an animation over the panel can darken bars. *)
and on_many_down ~party steps now =
  steps.wait timing.settle_ms;
  match Octopath0_actions.Game_screen.now steps with
  | Some s when many_down s ->
      let down = List.length (fallen s) in
      Ok { ending = Given_up (Too_many_down down); fallen = down }
  | Some _ | None -> play ~party steps { now with moves = now.moves - 1 }

let fight ~party steps =
  play ~party steps
    {
      phase = Before_money;
      heard = None;
      down = 0;
      moves = most_moves;
      prodded = false;
    }
