(** The files a run's kept frames go to ({!Effects.keep_run_frame}). *)

val prefix : string
(** How each kept frame's name begins. *)

type folder
(** A run's folder, and how many frames it kept under each stem. *)

val folder : string -> folder
(** The folder at this path, no frame kept yet. *)

val path : folder -> string -> string
(** The path of the file of this name in the folder. *)

val next_path : folder -> string -> string
(** The next frame's under this stem, counted from 1. In the name, the stem's
    letters are lower case and anything but a letter or digit is a dash. *)
