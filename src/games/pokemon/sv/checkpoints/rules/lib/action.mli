(** SV's checkpoint actions: its own event kinds, grouped by domain (movement,
    dialog and buttons, battles, menus and party/box, and story minigames). *)

(** A controller button a plan can press or mash. *)
type button =
  | A  (** A button. *)
  | B  (** B button. *)
  | X  (** X button. *)
  | Y  (** Y button. *)
  | L  (** L shoulder button. *)
  | R  (** R shoulder button. *)
  | Plus  (** + button. *)
  | Minus  (** - button. *)
  | Up  (** D-pad up. *)
  | Down  (** D-pad down. *)
  | Left  (** D-pad left. *)
  | Right  (** D-pad right. *)

val button_name : button -> string
(** Plan name for [button] (e.g. ["A"], ["L"], ["Plus"], ["Down"]). *)

val button_of_name : string -> button option
(** {!button_name} read back. *)

(** Map zoom change before moving the cursor to a flypoint. *)
type map_zoom =
  | Keep_zoom  (** Leave the map at its current zoom level. *)
  | Zoom_in  (** Press ZR once to zoom in. *)
  | Zoom_out  (** Press ZL once to zoom out. *)

(** Where a Titan battle's last phase ends. *)
type titan_end =
  | Closing_dialog
      (** A plan's ["dialog"], the default: a dialog box with no battle screen,
          the talk after the battle (a plan's [mash_until_overworld] follows),
          as the fork's battle that stops at a dialog box. *)
  | Overworld
      (** A plan's ["overworld"]: the battle leaves the screen, as the fork's
          battle that stops at the overworld (Klawf's, Great Tusk's or
          Orthworm's first phase, a battle of its own). *)

val titan_end_name : titan_end -> string
(** ["dialog"] or ["overworld"], as a plan writes it. *)

val titan_end_of_name : string -> titan_end option
(** {!titan_end_name} read back. *)

val move_slot_count : int
(** 4: the move slots a Pokémon has, 0..3 (a plan's [moves], a walk's
    [wild_move], a remembered move's slot). *)

val default_move_slots : int list
(** [[0; 2; 3; 1]]: the move slots a battle tries, in order, when its plan names
    none. *)

(** A place on the list of the Academy's places a dorm room's door opens. *)
type academy_place =
  | Schoolyard  (** 操場, a plan's ["schoolyard"]. *)
  | Principal_office  (** 校長室, a plan's ["principal_office"]. *)

val academy_place_name : academy_place -> string
(** The place as a plan writes it. *)

val academy_place_of_name : string -> academy_place option
(** {!academy_place_name} read back. *)

type party_slot = {
  slot : int;  (** The party slot, 1 (the lead) to 6. *)
  moves : Move_type.t list;
      (** The types its moves page shows, top first, 1 to 4; the slots below
          them must be empty. *)
}
(** What a [party_check] expects of one party member. *)

(** Overworld movement and fast-travel actions. *)
type move =
  | Walk of Walk_args.t
      (** A plan's [walk]: camera turns and timed walks, waypoint route, or
          indoor stick moves, then optionally until a dialog box. *)
  | Glide of Glide.t
      (** A plan's [glide]: turn to a heading, jump off a ledge on the ride and
          open the glider ({!Glide.walks}); a wild battle fails it. *)
  | Dismount
      (** A plan's [dismount]: press Plus to get off Koraidon or Miraidon after
          a ride no walk started (such as the ride tutorial), so the checkpoint
          ends on foot. *)
  | Fly of {
      from : string;  (** The fly place the player stands at. *)
      to_ : string;  (** The fly place to fly to. *)
      zoom : map_zoom;  (** Map zoom adjustment before cursor movement. *)
      route : Fly_route.t;  (** The two places' map and cursor move. *)
    }
      (** A plan's [fly]: open the map, switch to [to_]'s region when it is not
          [from]'s, optionally zoom, move the cursor to [to_] ([route]), and
          confirm fast travel until back in the overworld. *)
  | Fly_to_overlapping_flypoint
      (** A plan's [fly_to_overlapping_flypoint]: open the map, zoom out once,
          and fly to the flypoint under the player; fails if none is there. *)
  | Align_camera of { landmark : Camera_aim.landmark }
      (** A plan's [align_camera]: tap the camera until a far landmark's
          template sits at its target, so the next leg starts on a known
          heading. Fails when the landmark is not in its area: the player is not
          where the plan expects. *)
  | Seek_camera of { landmark : Camera_aim.landmark }
      (** A plan's [seek_camera]: as [align_camera], after turning the camera in
          steps of about 45 degrees until the landmark shows, for a spot a walk
          reaches facing any way. Fails after a full turn. *)
  | Keyframe_pose of { gate : Keyframe_gate.t }
      (** A plan's [keyframe_pose]: standing, the frame matched to the gate's
          key frames ({!Keyframe_gate}); fails [keyframe_pose_off] with the
          measured fits unless the gate holds within 2 s. *)

(** Dialog clearing and controller button actions. *)
type dialog =
  | Press_button of { button : button; count : int; wait_ms : int }
      (** A plan's [press_button]: press [button] [count] times with [wait_ms]
          cooldown after each press. *)
  | Mash_button of { button : button; duration_ms : int; wait_ms : int }
      (** A plan's [mash_button]: mash [button] for [duration_ms], then wait
          [wait_ms]. *)
  | Mash_until_overworld of {
      button : button;
      b_after_a : bool;
      stop_on_overworld : bool;
      limit_ms : int;
    }
      (** A plan's [mash_until_overworld]: mash [button] (default [A]) until the
          overworld; [b_after_a] adds B after each batch; [stop_on_overworld]
          cancels the batch on the first overworld frame without dialog;
          [limit_ms] caps total time (default 360000 ms, set higher for credits
          via ["limit_s"]). *)
  | Mash_until_white_triangle of { button : button; limit_ms : int }
      (** A plan's [mash_until_white_triangle]: mash [button] (["A"] or ["B"])
          until the Levincia gym's hide-and-seek triangle shows at the top
          right; fails after [limit_ms] (default 200000 for A, 100000 for B, the
          fork's checkpoint 52). *)
  | Mash_until_prompt of { answers : int list; settle_ms : int; limit_ms : int }
      (** A plan's [mash_until_prompt]: A on each finished dialog line until a
          choice prompt settles for [settle_ms]; when [answers] is non-empty,
          moves Down/Up by each offset and mashes A. Fails after [limit_ms]. *)
  | Talk_refusing_choice of {
      wait_for_talk : bool;
      pass_on_no_talk : bool;
      limit_ms : int;
    }
      (** A plan's [talk_refusing_choice]: a talk cleared with A that fails if
          it offers a choice, backing out with B; an A that starts no talk fails
          unless [pass_on_no_talk] (default false); fails after [limit_ms]
          (default 60000). *)

(** Battle actions. *)
type battle =
  | Trainer_battle of {
      heal : Heal_policy.Heal_rule.t list;
      partner_heal : Heal_policy.Heal_rule.t list;
          (** A double's partner heals the lower of the two battlers by these
              [hp_below] rules ({!Sv_actions.Partner_heal}); [[]], never. *)
      terastallize : bool;
      terastallize_every_turn : bool;
          (** When [true] alongside [terastallize], press R on every turn until
              Tera unlocks (e.g. the scripted Koraidon/Miraidon finale battle
              where Terastallization unlocks mid-battle). *)
      confirm_intro : bool;
      end_on_dialog : bool;
      event_timeout_s : int;
          (** How long the battle waits for its next menu or its end before it
              fails (default 240 s): longer where a story scene runs between two
              battles fought as one. *)
      double : bool;
      moves : int list;
      partner_moves : int list option;
          (** A double's partner's own slots, tried before [moves]; [None],
              [moves] alone. *)
    }
      (** A plan's [trainer_battle] ({!Sv_actions.Trainer_battle.run}): the lead
          heals by [heal] (a plan's ["heal"], or its older ["heal_max_uses"]);
          [moves] (default {!default_move_slots}) are tried in order, a slot
          left out never used. *)
  | Titan_battle of {
      phases : int;
      ends : titan_end;
      double_phases : int list;
      unlocks : Walk_args.ability list;
      moves : int list;
    }
      (** A plan's [titan_battle]: a Titan battle
          (PokemonSV_WorldNavigation.cpp), never fled, with [phases] (default
          1), [double_phases], last phase ending at [ends], [unlocks] ride
          abilities, and [moves] as [Trainer_battle]. *)

(** Menu, party, mart, box and academy-list actions. *)
type menu =
  | Open_menu  (** A plan's [open_menu]: X until the main menu. *)
  | Ensure_overworld
      (** A plan's [ensure_overworld]: wait for the overworld without controller
          input. *)
  | Remember_moves of { member : int; moves : Remember_move.t list }
      (** A plan's [remember_moves]: have party slot [member] (1 to 6) remember
          [moves] in order through the summary menu, checking each move's type
          icon, then return to the overworld. *)
  | Lead_with of { moves : Move_type.t list }
      (** A plan's [lead_with]: put the party member whose moves page shows
          [moves]' types, top first, in slot 1 (the lead) through the main
          menu's "Move", then check the lead's moves page. *)
  | Party_check of { slots : party_slot list }
      (** A plan's [party_check]: read each of [slots]' moves pages from the
          main menu and fail, naming every slot that differs with what it
          expected and read, unless each shows exactly its [moves]. Changes
          nothing in the game. *)
  | Mart of Mart_order.t
      (** A plan's [mart]: standing at a Pokémon Center's counter, buy
          {!Mart_order.t}'s lines from its shop, as the fork's Mass Purchase
          (Programs/General/PokemonSV_MassPurchase.cpp) buys them, then leave
          the shop. *)
  | Box_deposit of Transfer_zone.t
      (** A plan's [box_deposit]: on the box screen, the first [count] party
          members after the lead moved into the zone, which must read empty
          first ({!Sv_actions.Box_party_moves.deposit}). *)
  | Box_withdraw of Transfer_zone.t
      (** A plan's [box_withdraw]: on the box screen, the zone's slots moved
          onto the end of the party, the zone empty after
          ({!Sv_actions.Box_party_moves.withdraw}). *)
  | Pick_place_in_academy of { place : academy_place; max_presses : int }
      (** A plan's [pick_place_in_academy]: on the dorm door's place list, Down
          until [place] reads highlighted on two reads, then A; fails when the
          list never shows or after [max_presses] Downs (default 15)
          ({!Sv_actions.Pick_place_in_academy}). *)

(** Story set-piece and minigame actions. *)
type minigame =
  | Opening_movie
      (** PA 000, from the opening movie through the two bedroom stick moves. *)
  | Olive_roll
      (** A plan's [olive_roll]: run the Cortondo Olive Roll minigame course
          inside the arena until the finish line cutscene starts. *)
  | Esp_training
      (** A plan's [esp_training]: answer Dendra's ESP training, the Alfornada
          Gym test, until her speech bubble stops showing
          ({!Sv_actions.Esp_training}, PokemonSV_ESPTraining.cpp). *)
  | Star_barrage of {
      steps : Barrage_step.t list;
      lets_go_wait_ms : int;
      end_wait_ms : int;
    }
      (** A plan's [star_barrage]: a Team Star base's Star Barrage
          (PokemonSV_AutoStory_Segment_15.cpp), running [steps] with
          [lets_go_wait_ms] after each Let's Go and [end_wait_ms] at the end;
          succeeds when the minimap disappears. *)

(** An SV checkpoint action, grouped by domain. *)
type t =
  | Move of move  (** Movement and fast travel ({!move}). *)
  | Dialog of dialog  (** Dialog clearing and button presses ({!dialog}). *)
  | Battle of battle  (** Trainer and Titan battles ({!battle}). *)
  | Menu of menu  (** Menus, party, mart, box and academy list ({!menu}). *)
  | Minigame of minigame  (** Story set-pieces and minigames ({!minigame}). *)

include Engine_rules.ACTION with type t := t
