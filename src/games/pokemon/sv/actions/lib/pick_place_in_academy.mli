(** A plan's [pick_place_in_academy]: a place picked on the list of the
    Academy's places that a dorm room's door opens
    ({!Sv_readers.Academy_place_list}). Wait for the list; then, while the place
    is not highlighted on two reads half a second apart, Down once and read
    again; once it is, A. GamePilot's own: the fork presses a fixed count of
    Downs (PokemonSV_AutoStory_Segment_34.cpp), which drifted one or two rows
    past 操場 on the Switch (12-14). *)

val template : Sv_rules.Action.academy_place -> string
(** The place's description template, from the repo root
    ({!Sv_readers.Academy_place_list.schoolyard_template},
    {!Sv_readers.Academy_place_list.principal_office_template}). *)

val templates : Sv_rules.Action.academy_place -> string list
(** The place's description templates, one per language the game may be in:
    {!template} first, then English. *)

val shown_timeout_ms : int
(** How long the list has to show: 8000 ms. *)

val confirm_gap_ms : int
(** The wait between the two reads that find the place highlighted: 500 ms. *)

type game_steps = {
  wait_list_shown : timeout_ms:int -> bool;
      (** Whether the list shows within [timeout_ms]. *)
  read_described : unit -> bool;
      (** Whether the place is the highlighted row on the next frame. *)
  press_down : unit -> unit;  (** Down once, then the wait for the cursor. *)
  press_a : unit -> unit;  (** A once, with its cooldown. *)
  wait : int -> unit;  (** Nothing pressed for the given ms. *)
}
(** What picking a place reads and does in the game. *)

val pick :
  game_steps -> place:string -> max_presses:int -> (unit, string) result
(** The place ([place] names it in errors) picked: [Error] when the list does
    not show within {!shown_timeout_ms}, or the place is not highlighted after
    [max_presses] Downs. *)

val live_game_steps : unit -> game_steps
(** The Switch's: the reader on fresh frames, a Down held 160 ms with 600 ms
    after it, an A held 160 ms with 840 ms after it ({!Story_input.press}). *)

val run :
  picture:Wire.box ->
  template_pngs:string list ->
  place:Sv_rules.Action.academy_place ->
  max_presses:int ->
  (unit, Engine_run.Failure.cause) result
(** {!pick} on the {!live_game_steps} with the reader's probes subscribed
    ([template_pngs]: the bytes of {!templates}); a failure is the cause
    ["pick_place_in_academy"]. *)
