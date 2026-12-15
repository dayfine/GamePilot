(** Sweet Scent used from the overworld by a member counted from the party's
    end. Port of the overworld Sweet Scent of
    [PokemonFRLG/PokemonFRLG_Navigation.cpp]: the party opened, Up past CANCEL
    to the member, A until its menu shows ({!Party_actions.member_menu}), then
    the menu's second row, Sweet Scent, and its message. Where it differs: after
    more than {!max_errors} failures the fork throws; this returns [false]. *)

val max_errors : int
(** 5. *)

val up_presses : from_last:int -> int
(** [2 + from_last]: Up from slot 1 over CANCEL to the last member, then
    [from_last] more. *)

val use : log:(string -> unit) -> from_last:int -> unit -> bool
(** From the overworld; [false] after more than {!max_errors} tries whose member
    menu never showed. *)
