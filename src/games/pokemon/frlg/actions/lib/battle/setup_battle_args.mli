(** Pure JSON argument decoders and default bag for {!Setup_battle}. *)

open Battle_policy

val default_bag : (string * int) list
(** Optimistic battle-bag counts; pruned to 0 on the first missing lookup. *)

val string_list : string -> (string * Yojson.Safe.t) list -> string list
(** String elements of a JSON list field, or [[]] if absent. *)

val decode_policy :
  foes:string list -> (string * Yojson.Safe.t) list -> Turn_policy.policy
(** Decodes [setup_*] goals and [foe_threats] rows from action args. *)

val decode_budget : (string * Yojson.Safe.t) list -> Fight_budget.t option
(** Decodes [max_full_restores] and companion item caps, if present. *)
