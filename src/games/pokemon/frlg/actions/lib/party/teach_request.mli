(** The [teach] action's args and its two decisions: which party member learns
    the move and which known move it forgets. Ported from the fork's
    [PokemonFRLG_AutoStoryTeach] (the request and its forget choice); the
    screens are {!Teach_move}'s. *)

type t = {
  item : string;  (** ["tutor"], or the TM/HM's slug (["hm07"]). *)
  move : string;  (** The move's slug. *)
  slot : int option;  (** The member's party slot, from 1. *)
  species : string option;  (** Else the member by species; else slot 1. *)
  keep : string list;  (** Moves never forgotten: the first other one goes. *)
  forget : string option;  (** Else the move to forget, *)
  or_forget : string list;  (** or the first of these it knows. *)
}
(** One [teach] event's args: what to teach, to whom, and what may go. *)

val decode : Json_field.obj -> (t, string) result
(** ["item"] and ["move"] (required), optional ["slot"], ["species"], ["keep"],
    ["forget"] and ["or_forget"]. *)

val find_member : t -> Room_policy.member list -> Room_policy.member option
(** The member that learns the move: by [slot], else by [species], else the
    first. *)

val knows : t -> string list -> bool
(** Whether [moves] already hold the move (case ignored). *)

val pick_forget : t -> string list -> (int option, string) result
(** The 0-based row of the move to forget: [None] with fewer than four moves;
    with [keep], the first move outside it (else the first of the fallback order
    Tail Whip, Withdraw, Bubble, Tackle, Water Gun); otherwise [forget], then
    [or_forget]. [Error] when none is known. *)
