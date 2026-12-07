(** Reader: the Mystery Gift screens (main menu, Link Play, Mystery Gift) on the
    1080p frame:

    - the gift's card's white header: (0.30, 0.26, 0.40, 0.05), over 0.70 of it
      white (every channel 200 or over, which a capture card 0.9 as bright
      keeps);
    - the bottom text box, dark blue (red under 45, green under 70, blue 66 to
      144): its share of (0.26, 0.80, 0.48, 0.12).

    The card (a gift received) shows when its header does, over 0.70 of its top
    rows (600, 282, 720, 8) are white and the list's items 2 to 6 strips (below)
    are under 0.30 white, the card's dark body; one [core.color_count@1] probe
    reads each box. The top rows tell the card from the list under a question,
    whose header reads about 0.70 white (its first item) but whose top edge is
    the list's blue (cards 1.00 there, lists 0.00). The body tells the card from
    the white fade before it and the receive animation's white flashes (every
    strip 1.00; the cards' 0.07 at most). The text box is not needed: an item's
    card shows none. The Japanese card's white title bar covers the first item's
    strip, so that strip says nothing. The SAVE dialog is no card (its header
    0.28).

    A question's Yes/No box (as "stop receiving?" over the list): the
    highlighted answer's row is white right of its word, (1560, 665, 140, 40)
    for Yes and (1560, 745, 140, 40) for No, 1.00 white on it and 0.00 on the
    other; with the text box up, one white and the other under 0.30 is the
    question ({!question}). The "disconnect?" question is taken to use the same
    box.

    The Mystery Gift menu, its first row ("Get with Internet") highlighted:
    (1380, 380, 120, 40), right of the gift list's right end (1346), reads 1.00
    white on it and 0.00 on the list, the card and the questions over the list.
    Its row covers the list's second item's strip: without this probe the menu
    reads as the list with its cursor on item 2.

    The list: items 84 pixels apart from y 295. The selected item is white to
    its right end: the strip (1010, 310 + 84 k, 310, 40) is 1.00 white on it,
    0.00 on the others and on empty rows. The list is active when exactly one
    item is white (the others under 0.30) and under half the bottom box is dark
    blue. And the gift's name: a template of the name as an unselected item
    shows it (white on grey), matched in each item's name window (576, 554 + 84
    (k - 3), 436, 62): 0.003 at most on its own item, shifted too, and 0.070 at
    least elsewhere. The name is the game language's (English, French, Japanese
    and zh-Hans are cut); on the French list the English template scores 0.092
    at least everywhere. A long name can reach its item's strip (0.14 white). *)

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
