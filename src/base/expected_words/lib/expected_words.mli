(** Which of the words a screen can show a line of read text says. A reader of
    text ([core.ocr@1]) mistakes a character now and then and may take in a
    piece of the picture beside the word; the list of words that can be there
    settles what it was. *)

val find : (string * 'a) list -> string -> 'a option
(** What goes with the word that the text holds, at most a third of its
    characters wrong; the word with the smallest share wrong wins, then the
    longest ("Large plum" over "plum"). [None] when no word is held, or two that
    mean different things tie. Spaces and ASCII case do not count. *)
