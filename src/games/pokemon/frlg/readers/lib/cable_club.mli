(** Reader: the Cable Club's Direct Corner screens on a Pokémon Center's 2F, as
    the Switch's GBA app shows them (it plays a wireless adapter). GamePilot's
    own. The attendant's menu (TRADE CENTER / COLOSSEUM / EXIT) is a white
    window at the top left, the group menu (JOIN GROUP / BECOME LEADER / EXIT)
    one at the right, and the wireless screens (the leader's "1 player needed",
    the joiner's list of leaders) have a flat grey bar at the top. *)

(** One frame at the Direct Corner. *)
type screen =
  | Desk_menu  (** TRADE CENTER / COLOSSEUM / EXIT, cursor on TRADE CENTER. *)
  | Group_menu  (** JOIN GROUP / BECOME LEADER / EXIT, cursor on JOIN GROUP. *)
  | Link_screen
      (** A wireless screen: the leader's wait or the joiner's list. *)
  | Other  (** The overworld, a text box, anything else. *)

val desk_box_id : string
(** The attendant's menu window's probe id. *)

val group_box_id : string
(** The group menu window's probe id. *)

val top_bar_id : string
(** The wireless screens' top bar's probe id. *)

val probes : Wire.probe_spec list
(** The three boxes {!classify} reads. *)

val classify : Effects.measurements -> screen
(** The frame's {!screen}; a wireless screen first, as its windows are white
    too. *)
