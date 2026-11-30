(** Fly to a town from the overworld: START, POKéMON, the Fly user's slot, FLY
    on its menu, the town on the fly map, then the warp settle until the player
    stands in the town. Ported from the fork's AutoStory fly step
    (PokemonFRLG_AutoStoryFieldMoves: [open_fly_map()], [fly_to_town()]).

    The Start menu, the party and the member's menu are read ({!Menu_cursor}).
    The fly map has no reader here yet, so it is waited out by time
    ({!fly_map_wait_ms}) and its cursor moved by counted presses. The landing is
    the fork's judge (PokemonFRLG_AutoStoryFlyLanding: [judge_fly_landing()]): a
    fade watched from the town's A on, then, until the landing's time is up, a
    quiet overworld (the talk settle) showing another scene than the overworld
    before the Fly ({!Frlg_readers.Scene_signature}, for the fork's
    [left_departure()]). The fork also reads the player's facing; no reader for
    it here. *)

type plan = {
  town : Fly_towns.town;
  slot : int;  (** The Fly user's party slot, from 1. *)
  menu_row : int;
      (** FLY's row on its menu, from 1: SUMMARY, then the field moves in move
          order, so 2 when Fly is the only one. *)
}

val fly_map_wait_ms : int

val fly :
  log:(string -> unit) -> plan -> (unit, Pokemon_engine.Failure.cause) result
(** Fails as [no_start_menu], [no_party], [no_member_menu] or, from the settle,
    [battle] or [not_settled]; [fly_unavailable] (repeats) when the party is
    still open after choosing FLY (indoors, or the row did not open the fly
    map); [fly_no_takeoff] when no fade follows the town's A; [fly_no_landing]
    when the screen still shows the departure town and no warp fade was seen
    ({!landing_verdict}: the fly map closed and nothing happened). *)

(** How a landing look came out. *)
type landing =
  | Landed  (** The Fly has landed. *)
  | Look_again  (** Not yet: settle and look again. *)
  | No_landing  (** The landing's time is up: [fly_no_landing]. *)

val landing_verdict :
  warp_faded:bool -> left:bool -> past_deadline:bool -> landing
(** Once the overworld is quiet after the take-off: landed when the screen has
    left the departure town ([left], the fork's judge in
    Programs/AutoStory/PokemonFRLG_AutoStoryFlyLanding.cpp), or when the warp's
    fade was seen ([warp_faded]: after the take-off's fade, the fly map's close,
    cleared onto the departure town, a fade began again); else looked at again
    until the landing's time is up. Where we differ: the fork needs the screen
    changed, so a Fly to the town the player stands in, which lands back at its
    Fly spot on a screen much like the one it left, never lands there; the
    warp's fade is the landing too. *)

val warp_window_ms : int
(** 10000: how long after the take-off's fade the warp's fade is looked for: the
    fly map's fade clearing onto the departure town, its quiet with the bird
    over it (2.6 s in the fork's measure), then the fade into the destination. A
    take-off that saw the warp's fade itself (the fly map's missed) finds none
    and lands by the changed screen alone, 10 s later. *)

val takeoff_timeout_ms : int
(** 10000: the fade after the town's A, watched from the press on. *)

val landing_timeout_ms : int
(** 30000: the flight and the landing. *)
