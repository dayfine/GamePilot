(** The pictures the readers look for on the screen: words, button badges and
    landmarks cut from 1080p captures of the Traditional Chinese game. Each is
    found by grayscale correlation inside a search box. *)

(** One picture. *)
type t =
  | Turn_name of Party_member.t
      (** The acting member's name over the battle's command list; five members
          have one ({!turn_names}). *)
  | Card_name of Party_member.t  (** The name on a card of the ship's menu. *)
  | Healing_name of Party_member.t
      (** The healer named on the recovery page: [Healer] or [Reviver]. *)
  | Page_main_menu  (** The main menu's title. *)
  | Page_recovery  (** 恢復技能's title. *)
  | Page_formation  (** 編組隊伍's title. *)
  | Page_items  (** 道具's title. *)
  | Items_tab  (** The heading 道具 over the list of its healing tab. *)
  | Item_name of Healing_item.t
      (** The item's name in the list, with the blank after it: a larger item's
          name goes on with （大） and scores less. *)
  | Menu_hand  (** The hand beside a menu's row. *)
  | Boost_lower  (** The boost pill's L. *)
  | Boost_raise  (** The boost pill's R. *)
  | Message_received  (** 收到, of "收到 50000". *)
  | Message_no_escape  (** 無法, of "無法脫逃". *)
  | Message_escaped  (** 順利, of "順利脫逃". *)
  | Prompt_land  (** 登陸, beside the ship at an island. *)
  | Prompt_land_near
      (** The same prompt, drawn larger when the ship is right at the shore. *)
  | Boat  (** The boat at the cave's landing. *)
  | Octopus_lookout  (** The pillar over the path where the octopus sits. *)

val turn_names : Party_member.t list
(** The members whose {!Turn_name} there is a picture of. *)

val all : t list
(** Every picture. *)

val folder : string
(** The pictures' folder, from the repo's root. *)

val file : t -> string
(** The picture's file name in {!folder}. *)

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
(** Whether probe [id] found its picture: it correlates 0.8 or better. *)

val top : Effects.measurements -> string -> float option
(** The top edge of the picture found by probe [id], in 1080p pixels; [None]
    when it does not show. *)
