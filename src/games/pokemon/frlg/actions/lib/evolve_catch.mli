(** [--options evolve]: the stages a catch goes through before its deposit, for
    a copy meant for a later stage of its line (Dex Collection sets it per copy
    from the census and the living dex requirement's ["evolve"]). The
    ["evolve_catch"] action runs them ({!Candy_actions}). GamePilot's own. *)

(** How one evolution is reached. *)
type by =
  | Level of int  (** Rare Candies until it evolves, at this level. *)
  | Stone of string  (** An evolution stone ({!Evolution_stone.stones}). *)

type step = { into : string; by : by }
(** One evolution: the species it becomes, and how. *)

val declared : Run_options.declared
(** ["evolve"]: [<into>:<level or stone>,...], e.g. [metapod:7,butterfree:10] or
    [gloom:21,vileplume:leaf-stone]. *)

val to_text : step list -> string
(** The option's value for these steps. *)

val of_options : Run_options.t -> (step list, string) result
(** The run's steps; [[]] without the option. *)

val stored_as : Run_options.t -> string -> string
(** What a catch of this species is deposited as: the last step's species, or
    itself without (or with a bad) option. *)

val item : by -> string
(** The bag item a step uses: ["rare-candy"] or the stone. *)
