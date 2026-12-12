(** Which Repel the roamer's search ({!Roamer_search}) uses at Route 1's edge,
    and whether a [static_rng] runs that search. Any Repel keeps Route 1's wild
    Pokémon (Lv 2 to 5) away from a lead above Lv 5 and lets the roamer (Lv 50)
    through, so the search takes the plan's named Repel when the bag holds it,
    else the first of {!fallbacks} it holds. Not in the fork, which uses the
    bag's second row. *)

val fallbacks : string list
(** ["max-repel"], ["super-repel"], ["repel"]: the Repels tried, in this order,
    after the plan's own. *)

val choices : string option -> string list
(** The Repels to try, in order: the named one first, then {!fallbacks} less it;
    {!fallbacks} when none is named. *)

val of_args : Json_field.obj -> (string list, string) result
(** {!choices} for the action's optional ["repel"] (a slug, ["max-repel"]). *)

val roams : options:Run_options.t -> Json_field.obj -> bool
(** Whether a [static_rng] action's target is a roamer (its trigger, from its
    target or its ["trigger"], releases one), so its battle is found by the
    search. False for args that do not decode. *)

val use : log:(string -> unit) -> string list -> string
(** From the overworld: the first of these Repels the Items pocket holds, used
    ({!Bag_items}), and its name: the one under the pocket's cursor with no
    search when it is one of them. Fails as [no_repel] when it holds none. *)
