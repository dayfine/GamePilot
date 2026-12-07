(** Readers: FireRed's white text box, its advance arrow, and the Yes/No box
    that comes with a question. Ported from the fork's
    Inference/Dialogs/PokemonFRLG_DialogDetector (WhiteDialogDetector,
    AdvanceWhiteDialogDetector, SelectionDialogDetector); the boxes are theirs.
    The frame line above the box must not be white, so a white wall (the S.S.
    Anne's hull) is not a box. *)

val probes : Wire.probe_spec list
(** Every probe the three readers need. *)

val yes_no_probes : Wire.probe_spec list
(** The arrow probes {!yes_no_cursor} needs besides {!probes}; subscribed only
    while a question is answered. *)

(** {1 Thresholds} *)

val frame_min_white_sum : float
(** The frame line counts as white from this channel sum: above the light blue
    frame's (603-686), below a white wall's 765. {!dialog_up} wants the line
    below it, flat or not, so a fade to white is not a box. *)

val min_red_excess : float
(** The text area's pixels in the arrow's colour range (the fork's) have a mean
    red more than this above both green and blue (the fork's 160). The arrow
    reads 207.8 at least; black text and its shadow are out of range. *)

(** {1 Readers} *)

val dialog_up : Effects.measurements -> bool
(** The white text box shows. *)

val advance_arrow : Effects.measurements -> bool
(** The white text box shows with its red arrow: the page is done and A turns
    it. One [core.color_count@1] probe over the text area, as the fork filters
    that area to the arrow's red. Red text reads as an arrow too, as in the
    fork. *)

val selection_dialog : Effects.measurements -> bool
(** The white text box shows with a Yes/No box above its right end. Unlike the
    fork, the frame test of {!dialog_up} applies too: a white fade is not a
    question. *)

val yes_no_arrow : Effects.measurements -> bool option
(** The fork's [yes_no_cursor] (AutoStory/PokemonFRLG_AutoStoryActions) as it
    is: the Yes/No box's white right margin and its selection arrow, [Some true]
    on YES and [Some false] on NO, over any text box (a battle's teal one too:
    the caught Pokemon's nickname question). *)

val yes_no_cursor : Effects.measurements -> bool option
(** {!yes_no_arrow} over the white text box: a {!selection_dialog} whose arrow
    shows, [Some true] on YES and [Some false] on NO; [None] with no Yes/No box
    or no clear arrow. Read in the fork's arrow boxes
    (SelectionArrowDetector::arrow_box_for_position) by {!Cursor_column}. *)
