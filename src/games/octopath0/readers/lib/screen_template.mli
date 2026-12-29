(** The pictures the readers look for on the screen, cut from 1080p captures:
    icons and landmarks, the same in any language of the game. Its words are
    read as text ({!Screen_text}). Each picture is found by grayscale
    correlation inside a search box. *)

(** One picture. *)
type t =
  | Menu_hand  (** The hand beside a menu's row. *)
  | Boost_lower  (** The boost pill's L. *)
  | Boost_raise  (** The boost pill's R. *)
  | Lock
      (** The padlock on the player's own card: they cannot leave the party. *)
  | Boat  (** The boat at the cave's landing. *)
  | Octopus_lookout  (** The pillar over the path where the octopus sits. *)

val all : t list
(** Every picture the readers use. *)

val folder : string
(** The pictures' folder, from the repo's root. *)

val file : t -> string
(** The picture's path in {!folder}. *)

type names = t -> string
(** How a probe names a picture: its hash once uploaded to the daemon, its file
    for the offline probe tool. *)

val probe :
  names:names ->
  picture:Wire.box ->
  id:string ->
  t ->
  Switch.Native_box.t ->
  Wire.probe_spec list
(** Looks for the picture in the box, on every frame; none when the box is not
    wholly in the game's picture. *)

val shows : Effects.measurements -> string -> bool
(** Whether probe [id] found its picture: it correlates 0.75 or better. *)

val top : Effects.measurements -> string -> float option
(** The top edge of the picture found by probe [id], in 1080p pixels; [None]
    when it does not show. *)
