(** Readers: the party menu, its selected slot, its empty slots, and the mark a
    member's sprite carries for a held item or for mail. Ported from the fork's
    Menus/PokemonFRLG_PartyMenuDetector (with PartySlotDetector),
    PokemonFRLG_PartyEmptySlotDetector and PokemonFRLG_PartyHeldItemDetector;
    the boxes are theirs unless a reader says otherwise. Slots are 1 (the big
    box on the left) to 6. A tall message box hides the screen from
    {!party_menu}, as in the fork; the slot readers still read. *)

type mark = No_mark | Held_item | Mail

(** The list's layout: one big box (slot 1) and five rows, or a double battle's
    two big boxes (slots 1 and 2) and four rows. *)
type layout = Single | Double

val mark_name : mark -> string
val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val max_filled_stddev_sum : float
(** A slot's probe on the frame of an empty slot shows the frame's edge: its
    stddev sum is above this (the fork's 20); a member's name plate is flat
    there. *)

val min_item_red : float
(** The held-item icon's red band ((200, 60, 30) to (255, 160, 140), the fork's)
    covers at least this share of the icon's box (0.019 on a Switch icon, 0.08
    on mGBA; a sprite's own red can pass, hence the yellow)... *)

val min_item_yellow : float
(** ...and its yellow body (the fork's range) at least this share: an icon reads
    0.22 at least, sprites without one stay below on red and yellow together. *)

val min_mail_lavender : float
(** The mail icon's lavender ((200, 200, 240) to (240, 240, 255)) covers at
    least this share of the icon's box: the icon reads 0.093 at least, other
    party sprites below. *)

(** {1 Readers} *)

val layout : Effects.measurements -> layout option
(** The party menu's layout; [None] when it does not show. The double layout is
    unverified: written from pokefirered's window templates, with no capture of
    it yet. *)

val party_menu : Effects.measurements -> bool
(** Either layout shows. *)

val selected_slot : Effects.measurements -> int option
(** The slot with the orange border, in either layout; [None] when no slot or
    more than one has it. *)

val slot_empty : Effects.measurements -> int -> bool
(** Slot 2 to 6 shows an empty frame (the single layout's). Slot 1 is never
    empty: false. *)

val members : Effects.measurements -> int
(** Slots before the first empty one (1 to 6). *)

val mark : Effects.measurements -> int -> mark
(** The icon on slot [n]'s sprite (English layout; a Japanese game draws it
    further right). *)
