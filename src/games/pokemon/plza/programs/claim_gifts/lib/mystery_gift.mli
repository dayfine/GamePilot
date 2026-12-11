(** The Mystery Gift screens' presses and waits, from the main menu to a gift
    claimed. The screens are read by {!Plza_readers.Mystery_gift_screen} and the
    code keyboard by {!Switch.Code_keyboard}; their probes must be subscribed
    ({!probes}). A is pressed only on a screen where it answers what it shows,
    never on the gift list alone, where it would claim the selected gift;
    leaving the gifts is {!Leave_gifts}. Ours: the fork's PLZA programs have no
    Mystery Gift. *)

val probes :
  picture:Wire.box ->
  assets:Plza_readers.Blob_assets.t ->
  gift_name:string option ->
  Wire.probe_spec list
(** The main menu's, the gift screens', the keyboard's, the Boxes' (their
    cursor's cell's, their box title's and the first-time card's) and the SAVE
    dialog's probes; [gift_name] the uploaded template of an Internet gift's
    name in the game's language, [None] for a gift claimed by code. *)

val open_gifts : log:(string -> unit) -> (unit, string) result
(** From the main menu: to the Link Play row, A, Right twice, Down, A, onto the
    Mystery Gift menu, which must read; [Error] when it does not. *)

val open_internet_list : log:(string -> unit) -> (unit, string) result
(** "Get with Internet" and connect (A, A); the gift list must show, A pressed
    while it does not. *)

val choose_gift : log:(string -> unit) -> (unit, string) result
(** Down from the selected item to the gift's, which must be listed below it and
    be reached, then A to claim it. [Error] before A when the gift is not
    listed. *)

val choose_last_gift : log:(string -> unit) -> (unit, string) result
(** Fallback when no gift-name template exists for the language: step Down to
    the last listed Internet gift (stepping back Up if the list wraps) and press
    A to claim it. *)

val open_keyboard : log:(string -> unit) -> (unit, string) result
(** Down and A on the Mystery Gift menu; the code keyboard must show, A pressed
    while it does not. *)

(** What a code brought up. *)
type entered =
  | Listed  (** Its gift was listed and claimed (A). *)
  | Used_before  (** The game says the code was used before: no A. *)

val after_code : log:(string -> unit) -> string -> (entered, string) result
(** {!enter_code} after its +: the list, then A, or the "used before" message,
    with no A; [Error] when neither shows after 25 reads. *)

val enter_code :
  log:(string -> unit) -> picture:Wire.box -> string -> (entered, string) result
(** Types the code ({!Switch.Code_keyboard.type_code}), + (5 s); the gift list
    must show, then A claims the code's gift, or the "used before" message show.
*)

val card_shown : Effects.measurements -> bool
(** A gift's card: the gift was received. *)

val describe : Effects.measurements -> string
(** The gift screens' readings, for a log line. *)
