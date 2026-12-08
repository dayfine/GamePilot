(** The Sword and Shield readers [gamepilot ctl read swsh_NAME] runs once on the
    current frame: the screen readers of games/pokemon/swsh/readers, each
    subscribed for one frame on the game picture and printed as [field: value]
    lines, so a hand prober asks the game's own readers (not FireRed's) whether
    a battle, a menu or free control is up. No new thresholds: each field is one
    reader's verdict. Nothing here presses a button. *)

type reader = Ctl_script.reader = {
  name : string;
  doc : string;
  read : picture:Wire.box -> (string * string) list;
}
(** A reader [read NAME] runs (Ctl_script.reader), re-exported so the table's
    records can be written here. *)

val all : reader list
(** Every SwSh one-shot reader, by its name within the game; gamepilot's
    checkpoint families give each the [swsh_] prefix. *)
