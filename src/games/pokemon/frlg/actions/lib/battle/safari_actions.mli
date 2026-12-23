(** The Safari Zone's optimal turns: for a species and the Safari Balls left
    when its battle starts, the BALL / BAIT / ROCK / RUN to choose turn by turn.
    Ported from [PokemonFRLG/Programs/PokemonFRLG_SafariOptimalAction.cpp] and
    its tables ([Resources/PokemonFRLG/SafariOptimalAction/International/],
    gathered in [assets/safari_optimal_actions.json]). *)

(** A Safari battle menu choice, as the tables number them (0 to 3). *)
type action =
  | Ball  (** Throw a Safari Ball (0). *)
  | Bait  (** Throw bait: it flees less, is caught less (1). *)
  | Rock  (** Throw a rock: it is caught more, flees more (2). *)
  | Run  (** Leave the battle (3). *)

type t
(** The tables, by species. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** The asset's object: each species' 30 rows of action numbers. *)

val load : unit -> (t, string) result
(** {!of_json} on the asset, read once. *)

val max_balls : int
(** 30: the Safari Balls the gate gives, the tables' last row. *)

val actions : t -> species:string -> balls_left:int -> action list
(** The turns for [species] (lowercase, ["chansey"]) with [balls_left] Safari
    Balls; [[]] for an unknown species or a count outside 1..30, as the fork's
    [get_optimal_actions] gives none. *)

val turn : action list -> int -> action
(** The [n]-th turn's choice (from 0): the list's, then [Ball] once it is used
    up, as the fork's [auto_catch_safari]. *)

val name : action -> string
(** ["BALL"], ["BAIT"], ["ROCK"] or ["RUN"]. *)
