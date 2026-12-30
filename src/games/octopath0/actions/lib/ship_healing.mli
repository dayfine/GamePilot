(** Healing in the ship's menu: opens it, does what {!Healing_plan} says one
    step at a time, reading the party again after each, and closes it. Never
    presses + on the formation page, which removes a member. *)

type game_steps = {
  menu : Octopath0_readers.Ship_menu.t Game_screen.game_steps;
      (** The menu, read and pressed. *)
  read_party : unit -> (Healing_plan.party, string) result;
      (** The cards with their numbers, on the main or the recovery page. *)
  read_members :
    unit ->
    ( (Octopath0_readers.Party_place.t * Octopath0_readers.Character.t) list,
      string )
    result;
      (** Who stands where, on any page. *)
  read_money : unit -> (int, string) result;
      (** The money, on the main page. *)
  read_items :
    unit -> ((Octopath0_readers.Healing_item.t * int) list, string) result;
      (** The rows of the bag's healing items, on its tab of them. *)
}
(** What healing reads and does. *)

val live_game_steps :
  log:(string -> unit) ->
  party:Octopath0_readers.Character.t list ->
  picture:Wire.box ->
  game_steps
(** Healing on the console; {!Octopath0_readers.Ship_menu}'s probes must be
    subscribed. *)

type result = {
  money : int;  (** The money held. *)
  fallen : int;  (** The members down when the menu opened. *)
  sp_spent : int;  (** SP the healing used, what items gave back aside. *)
  items_used : int;  (** Items used from the bag. *)
  sp_found : int;  (** The party's SP together when the menu opened. *)
  sp_left : int;  (** The party's SP together when it closed. *)
  fit : (unit, string) Stdlib.result;
      (** {!Healing_plan.check_ready} of the healed party. *)
}
(** What healing found and left. *)

val heal : setup:Party_setup.t -> game_steps -> (result, string) Stdlib.result
(** From the ship: reads the money, heals the party and puts everyone at home,
    and closes the menu. An error leaves the menu open where it stopped. *)
