(** A field move used from the menu of the first party member whose menu lists
    it, the party opened once and no summary read. Ported from the fork's
    Programs/AutoStory/PokemonFRLG_AutoStoryPartyRoster.h and .cpp
    ([use_field_move()], [check_member_menu()], [PartyScreens]): A on a member
    opens its menu, which lists its field moves under SUMMARY
    ({!Member_menu_moves}). The member the run recorded for the move
    ({!Party_field_moves}) is tried first; if its menu does not list the move,
    its menu is closed with B and the others are scanned from the lead, in the
    same party menu. What is found is recorded; a scan where no member lists the
    move forgets the record.

    Where we differ: slots count from 1, and an egg's three-row menu is not read
    as a member's menu ({!Member_menu_moves}), so its member is a menu that did
    not open and the use ends as {!Menu_unread}, where the fork reads an egg's
    menu as listing no move. The fork's part of the same file that finds a
    member by its species ([open_member_menu_of()], [PartyCache]'s species) is
    not ported: GamePilot reads the party with {!Party_reading}. *)

type game_steps = {
  open_party : unit -> int option;
      (** From the overworld: the party menu opened; the number of members, or
          [None] if it did not open. *)
  open_member_menu : int -> bool;
      (** From the party menu, wherever its cursor is: this slot's menu opened.
      *)
  read_member_menu : unit -> Member_menu_moves.t option;
      (** The member's menu now open, as read; [None] if it is not read. *)
  close_member_menu : unit -> bool;
      (** B on the member's menu: back to the party menu, the cursor on the
          member. *)
  close : unit -> unit;  (** Back to the overworld from the party menu. *)
}
(** What a use reads and does in the game: the fork's [PartyScreens]. *)

(** How a use ended. *)
type 'a used =
  | Used of 'a  (** A member's menu listed the move: what [from_menu] gave. *)
  | No_member
      (** No member's menu lists the move (the fork's [FIELD_MOVE_NO_MEMBER]),
          or the party did not open. *)
  | Menu_unread
      (** No menu read lists it, but one was not read, or lists a field move
          whose name was not read (the move may be there), or a menu did not
          open or close (the fork's [FIELD_MOVE_MENU_UNREAD]). The record is
          kept. *)

val use :
  log:(string -> unit) ->
  game_steps ->
  Party_field_moves.t ->
  move:string ->
  species:string ->
  from_menu:(int -> 'a) ->
  'a used
(** The field move [move] (a slug, ["fly"]) used by the first member whose menu
    lists it: [from_menu] runs from that member's open menu with the move's row
    (SUMMARY is 0). The member found is recorded with [species] (empty when the
    plan names none). The party is closed when no menu lists it. *)
