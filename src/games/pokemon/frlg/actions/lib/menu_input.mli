(** The presses and waits every FireRed menu action is made of: a button press,
    a run of D-pad taps, and an await on a reader that fails the action with a
    named cause when the screen never comes. An action body raises
    {!Action_failed} through these and {!run} turns it into the story's outcome,
    so a flow reads as the list of its steps. *)

exception Action_failed of Pokemon_engine.Failure.cause

val fail : ?repeats:bool -> string -> string -> 'a
(** Raises {!Action_failed} with [Pokemon_engine.Failure.cause code detail]. *)

val raise_error : ('a, Pokemon_engine.Failure.cause) result -> 'a
(** Raises {!Action_failed} with an [Error]'s cause, or returns the [Ok]'s
    value. *)

val probes : Wire.probe_spec list
(** What the menu actions read: {!Scene_readings.probes}, the party and a
    member's menu, the bag and the money box. *)

val attempt : (unit -> 'a) -> ('a, Pokemon_engine.Failure.cause) result
(** The body's value, or [Error] with the cause it failed with. Subscribes no
    probes. *)

val run : (unit -> unit) -> (unit, Pokemon_engine.Failure.cause) result
(** Runs the body with {!probes} subscribed; [Error] with the cause it failed
    with. *)

val button_hold_ms : int
(** A button press: 160 ms held, as the fork's menus press. *)

val tap_hold_ms : int
(** A menu cursor tap: 80 ms held... *)

val tap_release_ms : int
(** ...then 240 ms released before the next, so the menu takes each one. *)

val screen_timeout_ms : int
(** How long a menu or a text box may take to show after the press that opens
    it: 3 s. *)

val press : ?cooldown_ms:int -> Wire.button -> unit
(** One press of the button, then [cooldown_ms] (default 0). *)

val taps : Wire.button -> int -> unit
(** [n] cursor taps of the button; none for [n <= 0]. *)

val mash : Wire.button -> int -> unit
(** The fork's [pbf_mash_button] for [ms]: a tap ({!tap_hold_ms} then
    {!tap_release_ms}) every 320 ms for that long. *)

val moves : from:int -> to_:int -> unit
(** Taps down (or up) that move a menu cursor from row [from] to row [to_], for
    a menu with no cursor reader (a Mart's list); the others move by reading
    ({!Menu_cursor}). *)

val await_screen :
  ?timeout_ms:int ->
  code:string ->
  string ->
  (Effects.measurements -> bool) ->
  Effects.measurements
(** The first frame the reader holds on; fails as [code] with
    ["<what> did not show"] after [timeout_ms] (default {!screen_timeout_ms}).
*)

val settle_back : label:string -> log:(string -> unit) -> unit
(** The talk settle ({!Scene_readings.settle}) back to a quiet overworld: B
    through the rest of a menu's or a talk's text. Fails as its cause. *)

val settle_closed : label:string -> log:(string -> unit) -> unit
(** Back to a quiet overworld after a menu or a battle closed, with no text or
    scene to come: the [Menu_closed] rule's 0.5 s quiet, B every 0.3 s, a
    fade-in waited out, not the talk's 5 s. Fails as its cause. *)

val fade_in_timeout_ms : int
(** How long {!await_fade_in} waits: 5 s. *)

val await_fade_in : code:string -> string -> unit
(** After a press that closes a menu through a black fade (the bag, the Trainer
    Card): waits until the fade-in is over
    ({!Frlg_overworld.Warp_fade_in.watch}), so the next B lands on a screen that
    takes it. Fails as [code] after {!fade_in_timeout_ms}. *)

val close_to_overworld : label:string -> log:(string -> unit) -> unit
(** From the party, a member's menu or a summary: B until the overworld shows
    with none of them, as the settle's [Menu_closed] rule closes it
    ({!Screen_state.Settle.rule}), waiting out a fade-in. Fails as its cause. *)

val max_pages : int
(** A presses {!answer_yes} gives the pages before the question must show: 8. *)

val page_press_ms : int
(** The wait after an A on a page, before the next look: 600 ms, the fork's
    [answer_yes_no] (300 ms after the press, then its 300 ms poll). A page whose
    arrow still shows gets another A: an A while it prints only hurries the
    text. *)

val question_input_ms : int
(** How long the Yes/No box shows before {!answer_yes} presses: 300 ms, the poll
    of the fork's [answer_yes_no] (AutoStory/PokemonFRLG_AutoStoryActions). The
    game drops an A that comes within a few ms of the box. *)

val answer_cooldown_ms : int
(** The fork's wait after its answer: 800 ms. *)

val answer_yes :
  code:string -> taken:(Effects.measurements -> bool) -> string -> unit
(** After a talk: A through its pages, then YES to the Yes/No box as the fork's
    [answer_yes_no] answers it; the screen [taken] (what YES leads to) also ends
    it once an A went in. Moves as {!Screen_state.Choice_talk}, a still box with
    no arrow a page too; fails as [code] when no page or question comes. *)

val answer_no : code:string -> string -> unit
(** After a talk: B through its pages, then NO (B) to the Yes/No box, waiting as
    {!answer_yes} does while the speaker walks with no box up; fails as [code]
    when no page or question comes. *)

val answer_yes_if_asked : timeout_ms:int -> bool
(** YES to a Yes/No box that shows within [timeout_ms], answered as
    {!answer_yes} answers it; whether one showed. *)

val press_until :
  ?max_presses:int ->
  code:string ->
  string ->
  Wire.button ->
  cooldown_ms:int ->
  (Effects.measurements -> bool) ->
  unit
(** Presses the button, [cooldown_ms] apart, until the reader holds (checked
    before each press and while it runs); at most [max_presses] (default 45),
    then fails as [code]. *)

val start_talk : code:string -> string -> unit
(** Facing someone: A until their text box shows, as the game can drop an A
    right after a menu closes; fails as [code] with ["<what> did not show"]
    after 3 presses. *)

val dpad : Grid_geometry.Direction.t -> Wire.button
(** The D-pad button of a direction. *)

val hold : hold_ms:int -> cooldown_ms:int -> Wire.button -> Wire.command
(** A press of the button held [hold_ms], then [cooldown_ms] released. *)

val close_press_ms : int
(** Between the B presses of {!close}: 500 ms. *)

val close : string -> (Effects.measurements -> bool) -> unit
(** B until the reader no longer holds: a bag, a party or a list closed, which
    the settle's look can't tell from the overworld. Fails as [not_closed]. *)

val max_faded_closes : int
(** How many times {!close_through_fades} closes: 3, the mail editor, the party
    and the bag after a mail is given. *)

val fade_start_ms : int
(** How long {!close_through_fades} looks for a fade when the reader did not
    hold as it began: 1 s. *)

val close_through_fades : string -> (Effects.measurements -> bool) -> unit
(** A bag or a party that closes through a black fade: {!close}, then waits for
    the fade-in, again while the reader still holds (a party opened from the bag
    fades back to the bag). Unlike the fork, which mashes B through fades, no B
    goes in during one. Fails as [not_closed]. *)
