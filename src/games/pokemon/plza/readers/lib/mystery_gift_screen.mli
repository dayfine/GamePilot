(** Reader: the Mystery Gift screens on the 1080p frame — the Mystery Gift menu,
    the 6-row gift list (selected row and gift name), Yes/No questions, bottom
    text messages, and a received gift's card.

    Gift name matching uses a per-language template (English, French, Japanese,
    and zh-Hans). Colour thresholds leave headroom for capture-card brightness
    variation. *)

val items : int
(** 6: the rows the list shows. *)

val probes : picture:Wire.box -> gift_name:string option -> Wire.probe_spec list
(** The card's, the items' and the gift name's probes, for a game picture at
    [picture] in the frame; [gift_name] the name template's reference, in the
    game's language. Without one the name is not matched ({!gift_item} is
    [None]). *)

val selected_item : Effects.measurements -> int option
(** The one white item, 0 the top; [None] when none or several are. *)

val list_active : Effects.measurements -> bool
(** The gift list, waiting for a choice. [false] for a missing probe, and on the
    Mystery Gift menu and a card (an item's card reads as the list with its
    first item selected otherwise). *)

val list_shown : Effects.measurements -> bool
(** The gift list (an item white), whatever is over it: A there could claim a
    gift. [false] on the Mystery Gift menu. *)

val gift_menu : Effects.measurements -> bool
(** The Mystery Gift menu, its first row highlighted. *)

val text_up : Effects.measurements -> bool
(** The bottom text box (a message or a question) shows: over 0.60 of it dark
    blue. *)

(** A question's highlighted answer. *)
type answer = Yes  (** Yes highlighted. *) | No  (** No highlighted. *)

val question : Effects.measurements -> answer option
(** A Yes/No question with the text box up, and its highlighted answer. *)

val message : Effects.measurements -> bool
(** A message in the text box, no question, card or gift list under it (the
    Mystery Gift menu may be): A only moves past it. *)

val gift_item : Effects.measurements -> int option
(** The item showing the gift's name (scored 0.03 at most, the best), when the
    cursor is not on it. *)

val card : Effects.measurements -> bool
(** A gift's card, with its text box or without: the gift was received. *)

val describe : Effects.measurements -> string
(** The items' white shares, the name scores and the card's shares, for a log
    line. *)
