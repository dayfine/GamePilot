(** Which medicine a battle heal uses, best first, without looking for the ones
    the bag does not hold: the Items pocket is read once in a battle, and what
    it holds is kept. The pocket keeps its cursor through a battle
    (pokefirered's gBagMenuState), so a repeat heal finds its item under the
    cursor. Not in the fork, whose heal searches the pocket for each item in
    turn. *)

type memory
(** What the Items pocket was read to hold, for one battle. *)

type game_steps = {
  at_cursor : string -> bool;  (** the cursor's row reads this item; no tap *)
  read_held : string list -> string list option;
      (** the pocket read once from its top: which of these it holds; [None]
          when a row did not read *)
  select : string -> bool;
      (** the cursor on this item, moved from the list's top unless it is there;
          [false] when it was not found *)
}
(** What the choice reads and presses in the open Items pocket. *)

val fresh_memory : unit -> memory
(** Nothing read yet. *)

val candidates : memory -> string list -> string list
(** The wanted items the pocket may hold: all of them before it was read. *)

val choose :
  game_steps -> memory -> medicines:string list -> string list -> string option
(** The first of the wanted items the pocket holds, the cursor on it; [None]
    when it holds none. Reads the pocket once for all [medicines], unless the
    best wanted item is already under the cursor; searches item by item when
    the pocket does not read. *)
