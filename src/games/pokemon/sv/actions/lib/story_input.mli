(** The fork's press shapes for SV AutoStory (PokemonSV_AutoStoryTools.cpp and
    the files it calls), over a checkpoint's [submit]: a button press (160 ms
    held, 840 ms after), a mash (80 ms held, 120 ms after, for the time given),
    a left-stick tilt (held, then 160 ms centred) and a wait; and a wait for a
    screen read to hold. Not the fork's: the mount and dismount, one Plus with
    the waits 02.02 and 02.03 first pressed it with (the fork,
    PokemonSV_AutoStoryTools.cpp, presses Plus, then opens the main menu to
    check). *)

type submit = Wire.command list -> unit
(** Sends the commands and returns once they are done. *)

type press_timing = { hold : int; release : int }
(** How long a press is held, and the wait after it, in ms. *)

val button : press_timing
(** A button press's 160 ms and 840 ms. *)

val poll_ms : int
(** 250: the wait between two screen reads. *)

val wait : submit -> int -> unit
(** [wait submit ms]: nothing pressed for [ms]. *)

val press_with : press_timing -> submit -> Wire.button -> unit
(** One press. *)

val press : submit -> Wire.button -> unit
(** {!press_with} {!button}. *)

val mount : submit -> unit
(** Mount Koraidon or Miraidon: Plus held 160 ms, then 1.5 s. *)

val dismount : ?release_ms:int -> submit -> unit
(** Get off Koraidon or Miraidon: Plus held 160 ms, then [release_ms] (default
    1.2 s, the wait 02.02's and 02.03's recorded wire logs hold). *)

val plan_button : Sv_rules.Action.button -> Wire.button
(** A plan's button, as the wire names it. *)

val mash : submit -> Wire.button -> int -> unit
(** [mash submit b ms]: [b] mashed for [ms]. *)

val stick : submit -> float * float -> int -> unit
(** [stick submit (x, y) ms]: the left stick at [x, y] (each -1 to 1, +y up) for
    [ms], then 160 ms centred. An out-of-range tilt sends nothing. *)

val right_stick :
  submit -> float * float -> hold_ms:int -> release_ms:int -> unit
(** The right stick at [x, y] for [hold_ms], then centred for [release_ms]. An
    out-of-range tilt sends nothing. *)

val stick_with :
  ?buttons:Wire.button list ->
  submit ->
  float * float ->
  hold_ms:int ->
  release_ms:int ->
  unit
(** {!stick} with its release given, and [buttons] (none by default) held with
    it. *)

val stick_move :
  submit -> release_ms:int -> Sv_rules.Walk_args.stick_move -> unit
(** A plan's stick move: its tilt for its time, with B held when it jumps; a
    move of 0 ms sends nothing. *)

val wait_for :
  submit:submit ->
  now:(unit -> float) ->
  read:(unit -> 'a) ->
  timeout_ms:int ->
  ('a -> bool) ->
  'a option
(** The first read that holds, reading every {!poll_ms} until [timeout_ms]
    passes; [None] then. *)
