(** Pure move-slot selection ranked by type effectiveness.

    Candidates keep the caller's plan order on ties, never pick [No_effect]
    while a better move is available, and fall back to plan order when no
    effectiveness is read ([Unknown]). *)

(** A move's type effectiveness against the active target, weakest first. *)
type effectiveness =
  | No_effect  (** immune (0x) *)
  | Not_very_effective  (** resisted *)
  | Unknown  (** unread or no effectiveness label *)
  | Effective  (** neutral (1x) *)
  | Super_effective  (** super effective *)

val rank : effectiveness -> int
(** Ordering score for {!effectiveness}: higher is better. *)

val effectiveness_name : effectiveness -> string
(** A short label for logs: ["no effect"], ["not very effective"], ["unknown"],
    ["effective"], ["super effective"]. *)

val of_option : effectiveness option -> effectiveness
(** [None] becomes {!Unknown}. *)

val order :
  ?excluded:int list ->
  ?available:(int -> bool) ->
  effectiveness:(int -> effectiveness) ->
  int list ->
  int list
(** Eligible slots from the input list sorted best effectiveness first,
    preserving plan order on ties. Drops any slot in [excluded] or where
    [available] returns [false]. *)

val choose :
  ?excluded:int list ->
  ?available:(int -> bool) ->
  effectiveness:(int -> effectiveness) ->
  int list ->
  int option
(** The first slot of {!order}, or [None] when no eligible slot remains. *)
