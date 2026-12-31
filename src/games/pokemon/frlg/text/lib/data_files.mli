(** Where the text reader's data lives in the repo: the glyph tables, the item
    and species names and the TM and HM moves under
    [src/games/pokemon/frlg/assets/] (made from pokefirered), and the move names
    there (made from Packages). Paths are relative to the repo root;
    {!Repo_io.Repo_files.locate} finds them from the working directory. *)

val glyph_table : string
(** The FRLG normal font's Latin glyphs. *)

val small_glyph_table : string
(** The FRLG small font's Latin glyphs. *)

val item_names_eng : string
(** English item names by pocket. *)

val species_names_eng : string
(** English species names by slug. *)

val easy_chat_words_eng : string
(** The English Easy Chat groups and words, in the editor's order. *)

val tm_hm_moves_eng : string
(** The moves the English TMs and HMs teach. *)

val move_names : language:string -> string
(** Move names by slug in this language (["eng"], ["deu"], ["fra"], ["ita"],
    ["spa"], ["jpn"]), made from Packages' [BattleMovesOCR.json]. *)

val data_lines : string -> string list
(** Splits a plain-text asset into lines, stripping trailing ['\r'] and dropping
    blank and ['#'] comment lines. *)

val map_ok : ('a -> ('b, 'e) result) -> 'a list -> ('b list, 'e) result
(** Maps [f] left to right, stopping on the first [Error]. *)

val load : (string -> ('a, string) result) -> string -> ('a, string) result
(** Reads [path] through {!Repo_io.File_io.read} and parses its contents. *)
