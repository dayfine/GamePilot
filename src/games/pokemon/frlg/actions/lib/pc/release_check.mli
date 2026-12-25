(** Whether the Pokémon under the hand in MOVE POKéMON may be released: a
    throwaway species, not an egg, not shiny, holding nothing and not nicknamed.
    What does not read refuses it. Also the look-and-press steps {!Release_box}
    shares. Matched in English. New: the fork releases nothing. *)

type summary = {
  species : string option;  (** The species slug, when it reads. *)
  shiny : bool;  (** The shiny star shows. *)
}
(** The summary's first page. *)

(** What the box screen's message box says. *)
type message =
  | Selected  (** "WOOPER is selected.", over its menu. *)
  | Question  (** "Release this POKéMON?". *)
  | Released  (** "WOOPER was released.". *)
  | Bye_bye  (** "Bye-bye, WOOPER!". *)

(** Where the YES/NO box's cursor is. *)
type answer =
  | Yes  (** Up: the release goes ahead. *)
  | No  (** Down, where the question starts. *)

type game_steps = {
  box : Box_to_party.game_steps;
      (** The box screen, its grid and PKMN DATA's lines. *)
  panel_occupied : unit -> bool option;
      (** PKMN DATA shows a Pokémon
          ({!Frlg_readers.Pc_box_screen.panel_occupied}). *)
  title_boxes : unit -> int list;
      (** With the hand on the title: the boxes (1..14) its name can be. *)
  menu_label : unit -> string option;
      (** The label under the Pokémon menu's cursor, in rows 0-4. *)
  read_message : string -> message option;
      (** The message, about a Pokémon of this species under its own name. *)
  read_answer : unit -> answer option;  (** The YES/NO box's cursor. *)
  read_summary : unit -> summary option;  (** [None] off its first page. *)
  wait : unit -> unit;  (** Between two looks at one screen. *)
}
(** What the check and the release read and do in the game. *)

val until : game_steps -> looks:int -> (unit -> 'a option) -> 'a option
(** The first value the read gives in this many looks. *)

val press_to :
  game_steps ->
  Wire.button ->
  looks:int ->
  still:(unit -> bool) ->
  (unit -> 'a option) ->
  'a option
(** The button, then {!until}; pressed again, a few times at most, only while
    [still] holds: the press was dropped. *)

val menu_looks : int
(** Looks for a menu, a message or a panel to show. *)

val open_menu :
  game_steps ->
  where:string ->
  string ->
  (unit, Pokemon_engine.Failure.cause) result
(** A on the Pokémon of this species: its menu open, the message naming it. A
    nickname fails as [release_nicknamed], no menu as [release_menu_unread]. *)

val to_label :
  game_steps ->
  where:string ->
  string ->
  (unit, Pokemon_engine.Failure.cause) result
(** The open menu's cursor down until this label reads under it, else
    [release_menu_unread]. *)

val check :
  game_steps ->
  throwaway:string list ->
  where:string ->
  (string, Pokemon_engine.Failure.cause) result
(** The species of the Pokémon under the hand when it may be released, the
    summary closed again. Else [release_egg], [release_shiny],
    [release_holds_item], [release_not_listed], [release_unread] or
    {!open_menu}'s and {!to_label}'s causes. *)
