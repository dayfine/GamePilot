(** What a PC deposit presses on each screen it reads, from the overworld facing
    the PC to the overworld again with every member stored: the fork's PC dialog
    (Programs/AutoStory/PokemonFRLG_AutoStoryPcStorage.cpp, [frlg/lean]) for a
    DEPOSIT, with its bounds (PokemonFRLG_AutoStoryPcRun.h). Pure. Unlike the
    fork: a member is found by PKMN DATA's species or by its slot ({!in_slot});
    several go in one visit; A goes only on a row whose label was read, so
    RELEASE is never reached; the box is the first with room, or the one named
    ({!start_targets}); and B on a message waits for a second look. *)

type look = {
  view : Frlg_readers.Pc_screen.view;
  label : string option;  (** The text of the cursor's row, when read. *)
  species : string option;  (** PKMN DATA's species slug, on the party panel. *)
  box_full : bool;  (** "The BOX is full." over the box chooser. *)
  remove_mail : bool;
      (** "Please remove the MAIL." over the party panel: the member holds Mail.
      *)
  hands : int list;
      (** On the party panel, the slots whose hand area is lit
          ({!Frlg_readers.Pc_screen.party_panel_hands}): the hand's and any
          white icon's. The cursor is the hand among them, by what changed since
          the last look (not in the fork, which takes the whitest). *)
}

(** The button a PC step presses next, a wait, or the walk done or failed (and
    why). *)
type press =
  | A
  | B
  | Up
  | Down
  | Left  (** Only in a withdraw ({!Pc_withdraw_steps}). *)
  | Right
  | Box_title
      (** START on a box screen: the hand to the box title (only in a withdraw).
      *)
  | Box_left
      (** LEFT held as the fork holds a box change, with the hand on the box
          title: the box before (only in a withdraw). *)
  | Box_right  (** RIGHT on the box title: the box after, as [Box_left]. *)
  | Wait
  | Done
  | Fail of string

type target = {
  species : string;
  slot : int option;
      (** The member's party slot (from 1) as read before the PC, when named:
          that member, not the last of its species. *)
}
(** A member to deposit. *)

val by_species : string -> target
(** The last member of this species without Mail. *)

val in_slot : slot:int -> string -> target
(** The member in this slot, which must show this species on PKMN DATA. *)

type t

val start_targets : ?box:int -> target list -> t
(** The members to deposit, in order. A slot is the party's as read before the
    first store; each store moves the later slots up, and the targets named by a
    later slot follow. With [box] (1..14), each goes to its first empty slot,
    the chooser turned RIGHT to it by count from Box 1; a full box fails. *)

val start : string list -> t
(** {!start_targets} by species. *)

val next : t -> look -> t * press

val deposited : t -> string list
(** The species stored so far, in order. *)

val pc_list_tops : string list
(** ["SOMEONE'S PC"; "BILL'S PC"]. *)

val deposit_row : string
(** ["DEPOSIT POKéMON"]. *)

val store_row : string
(** ["STORE"]. *)

val max_others : int
(** 10 looks in a row at a screen still changing: the fork's. *)

val boot_reads : int
(** 4 looks at the overworld after A at the PC: it did not boot. *)

val press_to_string : press -> string
