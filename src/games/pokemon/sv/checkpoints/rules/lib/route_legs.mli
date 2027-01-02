(** A long walk as the few lines a person would tell someone who already keeps
    to the corridor and keeps going ([docs/design/sv/SV-Route-Legs.md]). They
    are the whole plan of the walk: no places, headings, times or sticks. *)

(** A side of the way, as the player runs. *)
type side = Described_route.side = Left | Right

(** Where the way on lies, from the player. *)
type slope = Described_route.slope = Down | Up

(** What the player runs on. *)
type ground = Described_route.ground =
  | Grass
  | Bare  (** Anything but grass. *)

(** Where a leg sets off to, seen from the way the player came. *)
type go =
  | Ahead  (** On as before. *)
  | To_the of side  (** Around to that side first. *)

(** What a leg does with a landmark, named as in {!t}. *)
type toward =
  | To of string  (** Run to it. *)
  | Pass of { landmark : string; on : side }
      (** Run past it, with it on this side. *)

(** What can lie close beside the way. *)
type neighbour =
  | Wall  (** Run along until the way opens; alone, it only turns one back. *)
  | Drop  (** An edge to fall over. *)
  | Fence  (** A railing. *)
  | River  (** Water, deep or shallow. *)

type beside = { left : neighbour option; right : neighbour option }
(** [None]: nothing to know about that side. *)

val nothing_beside : beside
(** Nothing to know about either side. *)

val can_fall : neighbour option -> bool
(** Whether a step too far to that side may leave the way for good: over a drop,
    or off a river's bank, also where the leg runs down to that river. *)

(** How the game takes over from the walk. *)
type scene = Dialog  (** Someone talks. *) | Fade  (** The screen fades. *)

(** What ends a leg. *)
type until =
  | In_sight of string  (** This landmark is in view. *)
  | Passed of string
      (** The landmark it passes went out of view on its side. *)
  | On_ground of { ground : ground; after : ground option }
      (** The player is on this ground, once they were on [after]. *)
  | Scene of scene  (** The game takes over. *)

type leg = {
  name : string;  (** as a person would say it: "across the river" *)
  note : string option;  (** only for the reader of the file *)
  go : go;
  toward : toward option;  (** [None]: the corridor alone leads *)
  keep : side option;  (** the side to take where the way divides or is open *)
  slope : slope option;
      (** [Some Down]: the ground falls the way the leg runs, and the way on is
          hidden until the camera looks down *)
  beside : beside;
  until : until;
}
(** One stretch of the walk. *)

type landmark = {
  name : string;
  looks : string;  (** what a person sees *)
  read_by : string;  (** the reader that finds it *)
}
(** Something in the scenery to run by. *)

type t = private {
  legs : leg list;
  landmarks : landmark list;
  companions : bool;
}
(** A walk's legs, in order, all the landmarks they name, and whether companions
    walk along from the start. *)

val make : legs:leg list -> landmarks:landmark list -> (t, string) result
(** [Error] without legs; when two legs or two landmarks share a name; when a
    leg names a landmark that is not among them, or none names one that is; when
    a leg ends past a landmark it does not pass, or on the ground it must come
    from. *)

val with_companions : bool -> t -> t
(** Marks whether companions walk along from the start of the route. *)

val landmarks_of : leg -> string list
(** The landmarks a leg names: what it runs to or past, and what ends it. *)

val led_from : leg -> side -> neighbour option
(** What leads the leg from this side of it: a wall it runs along, or the river
    it runs down to. Only a leg that ends on bare ground runs down to one. *)
