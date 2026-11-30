(** Each move's base power and effect, by the plans' slugs (["leech-life"]), as
    a game's move data gives them: one line [<slug> <power> <effect>] per move
    (FireRed's is written from Packages' [BattleMoves.json] by
    [src/games/pokemon/frlg/assets/extract/extract_frlg_move_powers.py]). The
    effect names are Packages' (["sleep"], ["false-swipe"], ["absorb"]). Pure:
    the caller reads the file. *)

type move = {
  power : int;
      (** The base power: 0 for a status move, 1 for a move whose damage the
          game works out another way (Seismic Toss, Return), as in pret
          pokefirered src/data/battle_moves.h. *)
  effect_name : string;  (** What the move does besides its damage, by name. *)
}
(** One move's data. *)

type t
(** Every move's data, by slug. *)

val of_string : string -> (t, string) result
(** Parses the file's text; [#] lines and blank lines left out. [Error] names
    the first line that is not [<slug> <power> <effect>]. *)

val find : t -> string -> move option
(** This slug's data; [None] for a slug the file does not list. *)
