(** The main menu's cursor moved to a place, ported from the fork's
    [MainMenuDetector::move_cursor]
    (PokemonSV/Inference/PokemonSV_MainMenuDetector.cpp): read where the cursor
    is; on the wrong side, Right from the party column or Left from the list; on
    the right side, Up when the target is fewer than 4 rows above (rows wrap: 7
    on the left with the ride, 6 on the right), else Down; at the target, wait a
    second and read again before returning. At most 20 moves. The fork's [fast]
    presses are not ported. *)

(** The menu's two sides, as the fork's [MenuSide]. *)
type side = Left  (** the party column *) | Right  (** the list *)

type place = { side : side; row : int }
(** Where the cursor is: a side and its row, 0 at the top. *)

val lead_card : place
(** The lead's party card: left, row 0. *)

val step : at:place -> target:place -> Wire.button option
(** The press from [at] toward [target]; [None] at the target. *)

type game_steps = {
  read_place : unit -> place option;
      (** Where the cursor is, waiting for the menu; [None] when not read. *)
  press : Wire.button -> unit;  (** One press, its cooldown after. *)
  settle : unit -> unit;  (** The second's wait at the target. *)
}
(** What moving the cursor reads and does in the game. *)

val menu_game_steps : open_ms:int -> cooldown_ms:int -> game_steps
(** The Switch's: {!Sv_readers.Menu_highlight} and
    {!Sv_readers.Main_menu.party_cursor} read, each read waiting up to
    [open_ms]; [cooldown_ms] after each press. *)

val lead_card_with : game_steps -> (unit, string) result
(** With the main menu open, the cursor moved to the lead's card from anywhere
    (the list, or any party card the game remembered). [Error] when the menu is
    not read or the card not reached. *)

val to_lead_card : open_ms:int -> cooldown_ms:int -> (unit, string) result
(** {!lead_card_with} the {!menu_game_steps}. *)
