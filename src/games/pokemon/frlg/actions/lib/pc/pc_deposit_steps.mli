(** What a PC deposit presses on each screen it reads, from the overworld facing
    the PC to the overworld again with every member stored: the fork's PC dialog
    (Programs/AutoStory/PokemonFRLG_AutoStoryPcStorage.cpp, [frlg/lean]) for a
    DEPOSIT, pure so it runs in tests against looks made up by hand. Its bounds
    are the fork's (PokemonFRLG_AutoStoryPcRun.h: how many looks at a changing
    screen in a row, how many at the overworld after A).

    Where we differ: members are found by the species PKMN DATA shows under the
    hand, not by slot, picking the last matching occupied slot without Mail (new
    catches always append to the end of the party, so this stores the new catch
    rather than an earlier member of the same species, and skips any duplicate
    that holds Mail), or by its slot when the plan names it ({!in_slot}: the
    cursor to that slot, A once PKMN DATA there shows its species, a failure
    when it shows another); several in one visit; A is pressed only on a row
    whose label was read: the PC list's top row ("BILL'S PC" or "SOMEONE'S PC"),
    DEPOSIT POKéMON, and STORE on a Pokémon's menu, whose RELEASE is three rows
    below and never reached (the cursor is never moved there); the box is the
    first with room from the one the chooser opens on, RIGHT after "The BOX is
    full." (pokefirered's [Task_DepositMenu] prints it and waits for a key),
    where the fork names a box; on a message a wait first, B only when the next
    settled look reads a message too (the fork presses B on any message): "Which
    PC should be accessed?" is printed with no button wait and the PC list opens
    right behind it (pokefirered pc.inc: message, waitmessage, then the list),
    so a B on it can land as the list opens, cancel it and turn the PC off, as
    it did to {!Pc_box}'s walk on console B (2026-11-25). *)

type look = {
  view : Frlg_readers.Pc_screen.view;
  label : string option;  (** The text of the cursor's row, when read. *)
  species : string option;  (** PKMN DATA's species slug, on the party panel. *)
  box_full : bool;  (** "The BOX is full." over the box chooser. *)
  remove_mail : bool;
      (** "Please remove the MAIL." over the party panel: the member holds Mail.
      *)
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

val start_targets : target list -> t
(** The members to deposit, in order. A slot is the party's as read before the
    first store; each store moves the later slots up, and the targets named by a
    later slot follow. *)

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
