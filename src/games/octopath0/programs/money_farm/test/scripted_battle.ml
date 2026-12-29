module Cursor = Octopath0_readers.Battle_cursor
module Farm_party = Octopath0_money_farm.Farm_party
module Place = Octopath0_readers.Party_place
module Screen = Octopath0_readers.Battle_screen
module Words = Octopath0_readers.Battle_words

let party = Farm_party.recorded

type member =
  (Farm_party.role
  [@printer
    fun out role -> Format.pp_print_string out (party role).Farm_party.who.name])
[@@deriving show]

type place =
  (Place.t[@printer fun out at -> Format.pp_print_string out (Place.text at)])
[@@deriving show]

type skill_list = Own | Learned [@@deriving show { with_path = false }]

type move =
  | Uses of {
      who : member;
      list : skill_list;
      row : int;
      boost : int;
      on : place option;
    }
  | Defends of member
  | Escapes of member
[@@deriving show { with_path = false }]

type beat =
  | Turn of {
      actor : Farm_party.role;
      row : int;
      opens_on : Cursor.t;
      fallen : Place.t list;
      max_boost : bool;
    }
  | Message of Words.message
  | Playing of Place.t list
  | Spark
  | Nothing

(* Where an open turn's menus are. *)
type menu =
  | At of Cursor.t
  | Target of (Place.t option -> move) * Place.t option
      (** a skill's target; the move once it is known *)

type game = {
  mutable beats : beat list;
  mutable menu : menu option;  (** [None]: as the turn opened *)
  mutable partner : bool;  (** ZR brought the back partner in *)
  mutable boosts : int;
  mutable list : skill_list;  (** the open skill list *)
  mutable moves : move list;  (** the last first *)
}

let front row : Place.t = { row; side = Front }
let commands = 7
let skills = 5

let confirm game move =
  game.moves <- move :: game.moves;
  game.beats <- List.tl game.beats;
  game.menu <- None;
  game.partner <- false;
  game.boosts <- 0

let actor_of game actor = if game.partner then Farm_party.Thief else actor

let press_a game actor = function
  | At (Commands 5) -> confirm game (Defends actor)
  | At (Commands 6) -> confirm game (Escapes actor)
  | At (Commands r) ->
      game.list <- (if r = 1 then Own else Learned);
      game.menu <- Some (At (Skills 0))
  | At (Skills r) ->
      let skill on =
        Uses { who = actor; list = game.list; row = r; boost = game.boosts; on }
      in
      let ally =
        if game.list = Learned && r = 0 then Some (front 0) else None
      in
      game.menu <- Some (Target (skill, ally))
  | Target (skill, on) -> confirm game (skill on)

let shift by count r = (r + by + count) mod count

let press_arrow game by = function
  | At (Commands r) -> game.menu <- Some (At (Commands (shift by commands r)))
  | At (Skills r) -> game.menu <- Some (At (Skills (shift by skills r)))
  | Target (skill, Some at) ->
      let at = { at with row = shift by (List.length Place.all / 2) at.row } in
      game.menu <- Some (Target (skill, Some at))
  | Target (_, None) -> ()

let press game button =
  match game.beats with
  | Turn t :: _ -> (
      let menu = Option.value ~default:(At t.opens_on) game.menu in
      let actor = actor_of game t.actor in
      match (button, menu) with
      | Wire.A, _ -> press_a game actor menu
      | Up, _ -> press_arrow game (-1) menu
      | Down, _ -> press_arrow game 1 menu
      | B, At (Skills _) ->
          game.menu <- Some (At (Commands (if game.list = Own then 1 else 2)))
      | R, At (Skills _) -> game.boosts <- Int.min 3 (game.boosts + 1)
      | L, At (Skills _) -> game.boosts <- Int.max 0 (game.boosts - 1)
      | ZR, At (Commands _) -> game.partner <- true
      | _ -> ())
  | _ -> ()

let no_words : Words.t = { actor = None; boost = None; message = None }

let blank : Screen.t =
  { cursor = None; panel = None; ally = None; words = no_words }

let turn_screen game ~actor ~row ~opens_on ~fallen ~max_boost : Screen.t =
  let menu = Option.value ~default:(At opens_on) game.menu in
  let cursor, ally =
    match menu with At c -> (Some c, None) | Target (_, ally) -> (None, ally)
  in
  let boost : Words.boost =
    match game.boosts with
    | 0 -> Unboosted
    | 3 when max_boost -> Full
    | _ -> Partly
  in
  let actor =
    if cursor = None then None else Some (party (actor_of game actor)).who
  in
  {
    cursor;
    ally;
    panel = Some { acting_row = Some row; fallen };
    words = { actor; boost = Some boost; message = None };
  }

let screen game =
  match game.beats with
  | Turn { actor; row; opens_on; fallen; max_boost } :: _ ->
      turn_screen game ~actor ~row ~opens_on ~fallen ~max_boost
  | Message m :: _ -> { blank with words = { no_words with message = Some m } }
  | Playing fallen :: _ ->
      { blank with panel = Some { acting_row = None; fallen } }
  | Spark :: _ ->
      {
        blank with
        cursor = Some (Commands 0);
        panel = Some { acting_row = Some 3; fallen = [] };
      }
  | Nothing :: _ | [] -> blank

(* Time passes only while nothing waits for a press. *)
let rec await game ~timeout_ms holds =
  let s = screen game in
  if holds s then (
    if List.nth_opt game.beats 0 = Some Spark then
      game.beats <- List.tl game.beats;
    Some s)
  else
    match game.beats with
    | (Message _ | Playing _ | Spark | Nothing) :: (_ :: _ as later) ->
        game.beats <- later;
        await game ~timeout_ms holds
    | _ -> None

let steps beats =
  let game =
    { beats; menu = None; partner = false; boosts = 0; list = Own; moves = [] }
  in
  let steps : Octopath0_actions.Battle_turn.game_steps =
    {
      await = (fun ~timeout_ms holds -> await game ~timeout_ms holds);
      press = press game;
      wait = ignore;
      log = ignore;
    }
  in
  (steps, fun () -> List.rev game.moves)
