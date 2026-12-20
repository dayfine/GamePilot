(** [--options evolve]: the stages a catch goes through before its deposit, for
    a copy meant for a later stage of its line (Dex Collection sets it per copy
    from the census and the living dex requirement's ["evolve"]). The
    ["evolve_catch"] action runs them ({!Candy_actions}). GamePilot's own. *)

(** How one evolution is reached. *)
type by =
  | Level of int  (** Rare Candies until it evolves, at this level. *)
  | Stone of string  (** An evolution stone ({!Evolution_stone.stones}). *)
  | Trade of string option
      (** A link trade, holding this item ({!trade_items}) or none. The living
          dex requirement lists these; this action does not trade, so the option
          never holds one. *)

type step = { into : string; by : by }
(** One evolution: the species it becomes, and how. *)

val declared : Run_options.declared
(** ["evolve"]: [<into>:<level or stone>,...], e.g. [metapod:7,butterfree:10] or
    [gloom:21,vileplume:leaf-stone]. *)

val stage_declared : Run_options.declared
(** ["stage"]: the species whose living-dex slot this copy fills (Alakazam for
    an Abra the {!declared} steps take to Kadabra), for a [pc_deposit] to
    ["living_dex_stage"] ({!Deposit_target.Stage}). *)

val stage : Run_options.t -> string option
(** The run's {!stage_declared}, when set. *)

val trade_items : string list
(** The held items a FRLG trade evolution uses: [kings-rock], [metal-coat],
    [dragon-scale], [up-grade]. *)

val by_hand : step list -> step list
(** The steps before the first trade: what this save does alone. *)

val to_text : step list -> string
(** The option's value for the {!by_hand} steps. *)

val of_options : Run_options.t -> (step list, string) result
(** The run's steps, never a [Trade]; [[]] without the option. *)

val stored_as : Run_options.t -> string -> string
(** What a catch of this species is deposited as: the last step's species, or
    itself without (or with a bad) option. *)

val item : by -> string option
(** The bag item a step uses: ["rare-candy"] or the stone; [None] for a trade.
*)
