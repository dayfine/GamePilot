(** Ready-made catch policies for Ramanas Park's Kyogre and Groudon, over the
    BDSP steps of {!Battle_catch_steps}. Split from that module to keep it
    within the file-length limit. *)

type party_slots = {
  status_setter : int;  (** 1-based party slot of the status move user. *)
  status_move : int;  (** 1-based move slot of the status move. *)
  false_swiper : int;  (** 1-based party slot of the False Swipe user. *)
  false_swipe_move : int;  (** 1-based move slot of False Swipe. *)
  wall : int;  (** 1-based party slot of the defensive wall. *)
  wall_heal_move : int option;
      (** Optional 1-based move slot of the wall's recovery move. *)
  send_in_order : int list;
      (** Ordered 1-based party slots to send in after a faint. *)
}
(** Party slot mapping shared by {!kyogre_policy} and {!groudon_policy}. *)

val kyogre_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  ?heavy_chipper:Pokemon_catch.Catch_state.heavy_chipper_config ->
  party_slots ->
  Pokemon_catch.Catch_state.policy
(** Catch policy tuned for Ramanas Park Kyogre (sleep-first, optional tank
    heavy-chipper down to 20–30%, False Swiper, Aqua Ring re-chip threshold,
    Luxury Ball default). *)

val groudon_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  ?heavy_chipper:Pokemon_catch.Catch_state.heavy_chipper_config ->
  party_slots ->
  Pokemon_catch.Catch_state.policy
(** Catch policy tuned for Ramanas Park Groudon (sleep-first, optional tank
    heavy-chipper down to 20–30%, False Swiper, Rest re-chip threshold, Luxury
    Ball default). *)
