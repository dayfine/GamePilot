(** The [skip_if] conditions FireRed reads from the game: an event is skipped
    when the game already holds its result (review rule R5). A condition is a
    name below, with [:]-separated arguments where needed; [target_not_fossil]
    is {!Fossil_revival.skip_condition}. Any other name holds never: a plan's
    flag the run sets by nothing. A condition that cannot be read holds not, so
    its event runs; the log says why. *)

val pokedex_seen : string
(** ["pokedex_seen"]: [pokedex_seen:<species>], the Kanto Pokédex has the
    species seen or caught, read off its list ({!Pokedex_entry_steps}). *)

val pokedex_not_seen : string
(** ["pokedex_not_seen"]: the same read, the species not seen; for a step that
    stands in for the ones a [pokedex_seen] skips. *)

val pokedex_caught : string
(** ["pokedex_caught"]: the same read, the species caught (the Poké Ball on its
    row); a species seen in a trainer's party is not owned. Each Pokédex
    condition takes one species or more, [a,b,c], and holds when all do. *)

val party_slot_holds_mail : string
(** ["party_slot_holds_mail"]: [party_slot_holds_mail:<slot>], party slot 1..6
    shows the Mail mark ({!Mail_glitch_use.read_marks}). *)

val party_has_species : string
(** ["party_has_species"]: [party_has_species:<slug>], a party member is of that
    species, read off the summaries ({!Party_species.read_all}). *)

val bag_has_item : string
(** ["bag_has_item"]: [bag_has_item:<slug>:<min_qty>], the bag (the Berry Pouch
    for berries) holds at least [<min_qty>] (>= 1) ({!Bag_items.count},
    {!Berry_pouch.count}). *)

val coins_at_least : string
(** ["coins_at_least"]: [coins_at_least:<min>], the Coin Case holds at least
    [<min>] (>= 1) coins ({!Coin_case.read}; 0 with no Coin Case). *)

val on_map : string
(** ["on_map"]: [on_map:<map>], the player is reckoned on that map
    ({!Checkpoint_state.map_now}, answered by {!Checkpoint_game}): a Fly to the
    town it took off from lands nowhere. An unknown position holds not. *)

val route12_snorlax_gone : string
(** ["route12_snorlax_gone"]: Route 12's bridge is visibly clear, checked only
    from (14, 69) facing south by {!Checkpoint_game}. *)

val option_holds : Run_options.t -> string -> bool option
(** Evaluates [option:<key>=<val>] or [option:<key>!=<val>] against the run's
    options; [None] for any other condition string. *)

val on_map_arg : string -> string option
(** The map an [on_map:<map>] condition names; [None] for any other. *)

val check_on_map :
  fly_maps:(unit -> (string list, string) result) ->
  string list ->
  (unit, string) result
(** Checks that each [on_map:<map>] condition among these names a Fly
    destination's map ([fly_maps], loaded only when there is one), so a misspelt
    map cannot hold never and let the Fly run silently. *)

val reads_pokedex : string -> bool
(** The condition is a [pokedex_seen], [pokedex_not_seen] or [pokedex_caught]
    one: the run loads the species' names to check it. *)

val reads_species : string -> bool
(** The condition names a species (a Pokédex one or [party_has_species]): the
    run loads the species' names to check it. *)

val check_syntax : string -> (unit, string) result
(** Checks condition syntax ([party_slot_holds_mail:<slot>] in 1..6,
    [party_has_species:<slug>] non-empty, [bag_has_item:<slug>:<min_qty>] with
    [<min_qty>] >= 1, [coins_at_least:<min>] with [<min>] >= 1); any unknown
    condition name passes. *)

val check : Frlg_text.Species_names.t -> string -> (unit, string) result
(** Checks {!check_syntax}, that any Pokédex condition names a Kanto species by
    its slug, and that any [party_has_species] condition names a FireRed species
    by its slug; any other name passes. *)

(** The entry a Pokédex condition holds for. *)
type pokedex_want =
  | Seen  (** [pokedex_seen]: seen or caught *)
  | Not_seen  (** [pokedex_not_seen] *)
  | Caught  (** [pokedex_caught] *)

val answer :
  want:pokedex_want ->
  (Pokedex_entry.entry, Pokemon_engine.Failure.cause) result ->
  string * bool
(** What the log says of the Pokédex's entry, and whether the condition holds
    for it ([want]); never when the entry did not read. *)

val answer_all :
  want:pokedex_want ->
  entry:(string -> (Pokedex_entry.entry, Pokemon_engine.Failure.cause) result) ->
  string list ->
  string * bool
(** {!answer} for several species: holds when it does for each, and reads no
    further than the first it does not hold for. *)

val mail_answer :
  slot:int ->
  (Frlg_readers.Party_menu.mark list, Pokemon_engine.Failure.cause) result ->
  string * bool
(** What the log says of party slot [slot]'s mark, and whether it is
    [Party_menu.Mail]; [false] when the slot is empty or the party did not read.
*)

val species_answer :
  species:string ->
  (string option list, Pokemon_engine.Failure.cause) result ->
  string * bool
(** What the log says of whether [species] is among the party's read species,
    and whether the condition holds; [false] when the party did not read. *)

val bag_answer :
  min_qty:int ->
  (int option, Pokemon_engine.Failure.cause) result ->
  string * bool
(** What the log says of an item's bag count, and whether it is at least
    [min_qty]; [false] when the count did not read. *)

val coins_answer :
  min:int -> (int option, Pokemon_engine.Failure.cause) result -> string * bool
(** What the log says of the Coin Case's coin count, and whether it is at least
    [min]; [false] when the count did not read. *)

val holds : log:(string -> unit) -> string -> bool
(** Reads the condition from the game, in the effect context, from the
    overworld; logs ["[Skip] pokedex_seen:magikarp: seen."]. *)

val remembered : (string -> 'a) -> string -> 'a
(** [remembered read]: [read], asked at most once per key (a condition, a
    species); later asks get the first answer. *)

val read_once : log:(string -> unit) -> string -> bool
(** {!holds}, each game read (a species' entry, the party's marks, a bag item's
    count, ...) made once per checkpoint run and kept to its end, so an event
    that changes the answer does not skip the events after it. A checkpoint run
    asks for a fresh one. *)
