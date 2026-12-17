(** Per-fight item budget for budgeted AutoStory battles (Elite Four, Champion,
    and gym leaders). Ported from the fork's
    [PokemonFRLG_AutoStoryLeagueBudget.h] ([FightBudget], [budget_left],
    [spend_budget], [budget_text]). *)

type t = private {
  full_restore : int;
  x_special : int;
  x_speed : int;
  x_accuracy : int;
  guard_spec : int;
  elixir : int;
  hyper_potion : int;
  full_heal : int;
}
(** Maximum count of each budgeted item a single fight may spend. [elixir]
    covers both [elixir] and [max-elixir]; [hyper_potion] covers both
    [hyper-potion] and [max-potion]. Items not in this record (e.g. [potion],
    [super-potion], [antidote]) are unbudgeted. *)

val make :
  ?full_restore:int ->
  ?x_special:int ->
  ?x_speed:int ->
  ?x_accuracy:int ->
  ?guard_spec:int ->
  ?elixir:int ->
  ?hyper_potion:int ->
  ?full_heal:int ->
  unit ->
  t
(** Builds a {!t} with omitted item budgets defaulting to [0]. *)

val empty : t
(** All counts zero. *)

val left : t -> string -> int option
(** Remaining budget for [item] slug, or [None] if [item] is unbudgeted. *)

val spend : t -> string -> t
(** Decrements [item]'s budget by 1, floored at 0 (an over-budget KO-risk heal
    comes from the bag without going negative). *)

val within : bag:(string * int) list -> budget:t option -> string -> bool
(** [true] when [bag] holds at least 1 of [item] and [budget] (if [Some]) still
    has room for [item] (or [item] is unbudgeted). *)

val bag_count : (string * int) list -> string -> int
(** Count of [item] in [bag], or 0 when absent. *)

val spend_bag : (string * int) list -> string -> (string * int) list
(** Decrements [item]'s count in [bag] by 1, floored at 0. *)

val to_string : t -> string
(** Compact one-line summary for battle logs
    (["FR 3, X Sp 4, X Spe 2, X Acc 2, GS 1, Elixir 1, Hyper 2, FH 1"]). *)
