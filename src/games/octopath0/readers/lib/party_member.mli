(** The eight members of the money farm's party, named by their job in it, and
    the place each fights from. *)

(** A member, by their job. *)
type t =
  | Healer  (** 畢烏斯: passes his BP on, and heals the front between rounds. *)
  | Reviver  (** 席亞莎: revives the fallen between rounds. *)
  | Netter  (** Kosmos: nets the octopus, so it acts last. *)
  | Netter_reserve  (** 海德妮, behind {!Netter}. *)
  | Decoy  (** 歐爾貝克: draws the octopus's attacks. *)
  | Thief  (** 克爾薩斯: behind {!Decoy}, comes forward to escape. *)
  | Collector  (** 芬恩: takes the money. *)
  | Collector_reserve  (** 黛麗緹雅, behind {!Collector}. *)

val all : t list
(** All eight, front then back, row by row. *)

val name : t -> string
(** The member's name as the game writes it. *)

(** The column of the party a member stands in. *)
type side =
  | Front  (** The left column, who fights. *)
  | Back  (** The right column, who waits behind the front. *)

type place = { row : int; side : side }
(** A place in the party; [row] is 0 to 3 from the top. *)

val places : place list
(** The eight places, front then back, row by row. *)

val home : t -> place
(** Where the member stands when a round starts. *)

val place_text : place -> string
(** ["row 3 back"], counted from 1. *)
