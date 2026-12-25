(** The wallpaper round a PC box's title, read with the hand on the title, for
    {!Ace_code} to tell the boxes apart. New, not in the fork. *)

(** What one frame shows round the title. *)
type t =
  | No_box_screen
      (** No frame came, or the frame does not show the box screen
          ({!Frlg_readers.Pc_screen.box_screen_shown}). *)
  | Shows of Frlg_readers.Pc_box_screen.wallpaper option
      (** The box screen, its bar showing this one of the new game's four
          wallpapers ({!Frlg_readers.Pc_box_screen.title_wallpaper}); [None] for
          any other. *)
  | Stars  (** The living dex's own on Box 1. *)

val read : unit -> t
(** One frame's reading. *)
