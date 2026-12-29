(** Which of the words a screen can show a line of read text says. A reader of
    text ([core.ocr@1]) mistakes a character now and then and may take in a
    piece of the picture beside the word; the list of words that can be there
    settles what it was. *)

val find : (string * 'a) list -> string -> 'a option
(** [find words text]: what goes with the word that [text] holds. Spaces and the
    case of ASCII letters do not count. A word is held when at most a third of
    its characters are wrong, missing or extra at its best place in [text]; the
    word with the smallest share of wrong characters wins, then the longest
    ("Large plum" over "plum"). [None] when no word is held, or when two that
    stand for different things are equally good. *)
