(** The icon templates {!Icon_match} reads species by: each filled slot's icon
    ({!Box_icon.icon}) cut from a HOME box whose species are known, the user's
    own living dex ({!living_dex_species}) and the dex-sync layout's boxes.
    Harvested on the console at run time and kept in the run folder as JSON
    lines, one template per line; never images from outside the console. *)

type t = {
  national_dex : int;
  box : int;  (** the HOME box it was cut from *)
  slot : int;  (** 1 to 30, row by row *)
  icon : string;  (** {!Box_icon.width} x {!Box_icon.height} gray bytes *)
}
(** One slot's icon and the species it shows. *)

val last_national_dex : int
(** 1025, the last species the living dex holds. *)

val first_living_box : int
(** 21, the box that holds National Dex 1 to 30: boxes 1 to 20 are the user's
    staging area. *)

val living_dex_species : box:int -> slot:int -> int option
(** The species the living dex keeps in that box and slot: every other box from
    {!first_living_box} holds the next 30. [None] for the boxes between them, a
    box before the first, or past {!last_national_dex}. *)

val slot_number : Box_view.slot -> int
(** The slot's number, 1 to 30 row by row. *)

val slot_of_number : int -> Box_view.slot
(** HOME's box slot with that number (1 to 30). *)

val harvest :
  box:int -> species:(int -> int option) -> Effects.measurements -> t list
(** The templates of one frame of HOME box [box]: each slot (1 to 30) that
    [species] names and that reads filled ({!Box_view.empty} false, its window
    read), in slot order. *)

val to_json : t -> Yojson.Safe.t
(** [{"national_dex", "box", "slot", "width", "height", "icon"}], the icon's
    bytes in base64. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** A template as {!to_json} writes it; an error when its size is not
    {!Box_icon.width} x {!Box_icon.height}. *)

val to_lines : t list -> string
(** One {!to_json} object per line. *)

val of_lines : string -> (t list, string) result
(** The templates of a file {!to_lines} wrote; blank lines skipped, an error
    names the first bad line. *)
