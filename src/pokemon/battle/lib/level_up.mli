(** Everything after "a member levelled", for every member that did: each
    level's stats window, the moves each level offers answered by the member's
    {!Level_up_policy.policy}, and each evolution let run or cancelled, until
    the screen is back where the context ends. The context comes as
    {!game_steps}; {!Battle_level_up_steps} builds a battle's, and a Rare Candy
    is the one-member case. It never matches text: the steps tell screens apart
    by layout, and may read only the member's nickname (language-dependent). *)

(** A member as the game steps know it: its party slot (from 1) where the
    context knows it, or the nickname read off the text. Two members sharing a
    nickname are told apart by the order, and the log says so. *)
type who =
  | Slot of int  (** party slot, from 1 *)
  | Nickname of string  (** nickname read off the text box *)

(** What the screen asks for next. *)
type look =
  | Exp of who option
      (** "<MON> gained <N> EXP. Points!": the next levels are this member's *)
  | Stats of who option  (** a level's stats window, pressed through *)
  | Move_prompt  (** a YES/NO: a move to delete for the one offered *)
  | Forget_list
      (** the list to forget from, though no YES was given (an A meant for the
          text before took it) *)
  | Evolving of who option  (** an evolution scene, no question on it *)
  | Back  (** where the context ends: the bag, the battle, the overworld *)
  | Timed_out  (** none of these within the game steps' bound *)

type forget_list = {
  offered : string option;  (** the fifth row: the move offered *)
  known : string option list;  (** rows 0-3 *)
}
(** What the list to forget from shows when read. *)

(** How an evolution scene left off. *)
type scene =
  | Continues  (** a question or a page of it shows *)
  | Ended  (** the scene faded out or ended *)

type game_steps = {
  next : unit -> look;
      (** Presses through text and stats windows (never B) until a {!look}. *)
  open_list : unit -> bool;
      (** On a {!Move_prompt}: YES and on until the list to forget from shows.
      *)
  read_list : unit -> forget_list;
  forget : int -> bool;
      (** On the list: move [i] (0-3) chosen, the list gone. False when its
          cursor did not read there. *)
  leave_list : unit -> bool;
      (** On the list: B off it, then YES to stop teaching. *)
  decline : unit -> bool;
      (** On a {!Move_prompt}: NO, then YES to stop teaching. *)
  evolution : cancel:bool -> scene;
      (** On {!Evolving}: B held if [cancel], else nothing pressed, until the
          scene shows something else. *)
  log : string -> unit;  (** Where {!run} logs each answer. *)
}
(** What this module reads and does on the context's screens: {!run} decides,
    the steps only press and read. The Rare Candy action and
    {!Battle_level_up_steps} build them. *)

type member = {
  slot : int;  (** party slot, from 1 *)
  species : string;  (** a slug; picks the member's policy *)
  nickname : string option;
      (** the name the game's text shows, when the context knows it *)
}
(** A member that may level. *)

(** Whether a member met an evolution and how it was answered. *)
type evolution =
  | No_evolution  (** no evolution scene showed for this member *)
  | Evolved  (** the evolution was let run *)
  | Cancelled  (** the evolution was cancelled with B *)

type outcome = {
  member : member;
  levels : int;  (** stats windows shown: the levels gained *)
  learned : Level_up_policy.move_rule list;  (** in order *)
  declined : string option list;  (** the moves declined, when read *)
  evolution : evolution;
}
(** What came of one member's level-ups in a run. *)

type session
(** A multi-phase level-up run in progress, such as a trainer battle where a
    member levels up mid-battle and evolves after the battle ends. *)

val max_looks : int
(** {!look}s before it fails: 200 per phase (six members, several levels each).
*)

val start :
  game_steps ->
  Level_up_policy.t ->
  members:member list ->
  (session, string) result
(** Starts a level-up session for [members] (in party order; must be non-empty).
*)

val step_until_back : session -> (unit, string) result
(** Answers screens from [session] until {!Back}, keeping per-member state
    (levels gained, whose screens are active, last evolution scene) for any
    later phase in the same battle. *)

val outcomes : session -> outcome list
(** Each member's outcome so far, in [members]' order. *)

val run :
  game_steps ->
  Level_up_policy.t ->
  members:member list ->
  (outcome list, string) result
(** {!start}, {!step_until_back}, and {!outcomes}: one phase until {!Back}.
    [Error] with why: nothing showed, a question did not come, the list did not
    show or its cursor did not read, a screen with no member to belong to, too
    many looks. Logs each answer. *)

val evolution_name : evolution -> string
(** ["none"], ["evolved"], ["cancelled"]. *)

val describe : outcome -> string
(** ["1 level; learned mean-look; declined none; evolution none"]. *)
