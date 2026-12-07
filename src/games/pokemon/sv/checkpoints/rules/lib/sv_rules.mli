(** SV's rules for the checkpoint engine ({!Engine_rules.GAME_RULES}). Pure, and
    each part prints itself: how a plan writes them is {!Sv_plan_format}, and
    what a run keeps {!Engine_event_snapshot.Zone_event_snapshot}; {!Sv_engine}
    applies the engine to all three. *)

module Walk_args = Walk_args
(** {!Walk_args}: a walk's legs and end. *)

module Fly_route = Fly_route
(** {!Fly_route}: a fly's map region and cursor move, from its places. *)

module Barrage_step = Barrage_step
(** {!Barrage_step}: one step of a Star Barrage's Let's Go script. *)

module Move_type = Move_type
(** {!Move_type}: a move's type, as its icon shows it. *)

module Remember_move = Remember_move
(** {!Remember_move}: one move a party member remembers. *)

(** Where the player stands: a zone ({!Engine_rules.Zone_pose}). *)
module Pose :
  Engine_rules.POSE
    with type t = Engine_rules.Zone_pose.t
     and type observed = Engine_rules.Zone_pose.observed

(** SV's actions: its own event kinds. *)
module Action : sig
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
        (** A plan's ["dialog"], the default: a dialog box with no battle
            screen, the talk after the battle (a plan's [mash_until_overworld]
            follows), as the fork's battle that stops at a dialog box. *)
    | Overworld
        (** A plan's ["overworld"]: the battle leaves the screen, as the fork's
            battle that stops at the overworld (Klawf's, Great Tusk's or
            Orthworm's first phase, a battle of its own). *)

  val titan_end_name : titan_end -> string
  (** ["dialog"] or ["overworld"], as a plan writes it. *)

  val titan_end_of_name : string -> titan_end option
  (** {!titan_end_name} read back. *)

  val default_move_slots : int list
  (** [[0; 2; 3; 1]]: the move slots a battle tries, in order, when its plan
      names none. *)

  (** An SV checkpoint action. *)
  type t =
    | Opening_movie
        (** PA 000, from the opening movie through the two bedroom stick moves.
        *)
    | Walk of Walk_args.t
        (** A plan's [walk]: camera turns and timed walks, waypoint route, or
            indoor stick moves, then optionally until a dialog box. *)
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
      }
        (** A plan's [mash_until_overworld]: [button] (default [A]) mashed until
            the overworld; [b_after_a] (a plan's ["b_after_a": true]) B after
            each 2 s; [stop_on_overworld] (a plan's ["stop_on_overworld": true])
            races the mash batch and cancels on the first overworld frame
            without dialog. *)
    | Open_menu  (** A plan's [open_menu]: X until the main menu. *)
    | Ensure_overworld
        (** A plan's [ensure_overworld]: wait for the overworld without
            controller input. *)
    | Dismount
        (** A plan's [dismount]: get off Koraidon or Miraidon (Plus, then 1.5
            s), for a ride no walk started (01.20-treasure-hunt's first mount,
            the story's ride tutorial), so the checkpoint ends on foot. Plus
            whatever the walks' tracked travel holds; a walk's own ride is left
            by a later walk on foot or by the checkpoint's last walk. *)
    | Trainer_battle of {
        heal_max_uses : int;
        terastallize : bool;
        confirm_intro : bool;
        double : bool;
        moves : int list;
      }
        (** A plan's [trainer_battle]: play a trainer battle through
            {!Pokemon_battle.Scripted_battle}, rotating past refused moves
            (Disable / 0 PP) and sending in party backups on faint. When
            [heal_max_uses > 0], heals reactively from Medicine row 0 when
            active HP is low. When [terastallize] is [true], presses [R] before
            the first move confirmation to Terastallize the active Pokémon.
            [confirm_intro] advances the pre-battle dialogue with A. [double] is
            a double battle: each move is confirmed on the target screen.
            [moves] (a plan's ["moves"], default {!default_move_slots}) are the
            move slots (0 to 3) tried in order, the next once the game refuses
            one; a slot left out is never used, so a plan keeps a resisted move
            out of a fight. *)
    | Titan_battle of {
        phases : int;
        ends : titan_end;
        double_phases : int list;
        unlocks : Walk_args.ability list;
        moves : int list;
      }
        (** A plan's [titan_battle]: one battle against a Titan, played as the
            fork's wild battle that presses A (PokemonSV_WorldNavigation.cpp) by
            {!Pokemon_battle.Scripted_battle}, never fled. [phases] (a plan's
            ["phases"], default 1) parts split by a talk inside the battle
            (Bombirdier's 2: Arven's sandwich), each part to a dialog box, then
            A until the battle menu is back; the last part to [ends] (a plan's
            ["end"]). [double_phases] (a plan's ["double_phases"], default none)
            are the phases fought as a double battle, each move confirmed on the
            target screen: Bombirdier's second, where a partner fights beside
            the lead. [unlocks] (a plan's ["unlocks"], default none) are the
            ride abilities the Titan's win gives (Klawf's ["dash"], Bombirdier's
            ["swim"]), on the last event of a Titan whose phases are separate
            battles. A Titan whose phases are separate battles is one event per
            battle. [moves] as {!Trainer_battle}'s, for every phase. *)
    | Olive_roll
        (** A plan's [olive_roll]: run the Cortondo Olive Roll minigame course
            inside the arena until the finish line cutscene starts. *)
    | Star_barrage of {
        steps : Barrage_step.t list;
        lets_go_wait_ms : int;
        end_wait_ms : int;
      }
        (** A plan's [star_barrage]: a Team Star base's Star Barrage, played as
            the fork's script of walks, camera turns and Let's Go presses
            (checkpoint 33 in PokemonSV_AutoStory_Segment_15.cpp), each Let's Go
            followed by [lets_go_wait_ms] (a plan's ["lets_go_wait_ms"], default
            6000), then [end_wait_ms] (default 20000). It ends when the minimap
            goes (the barrage won, the boss's scene), as the fork's run under a
            no-minimap watcher; a script played out with the minimap still up
            fails. *)
    | Fly of {
        from : string;  (** The fly place the player stands at. *)
        to_ : string;  (** The fly place to fly to. *)
        zoom : map_zoom;
        route : Fly_route.t;  (** The two places' map and cursor move. *)
      }
        (** A plan's [fly]: open the map, switch to [to_]'s region when it is
            not [from]'s, optionally zoom, move the cursor to [to_] ([route]),
            and confirm fast travel until back in the overworld. *)
    | Fly_to_overlapping_flypoint
        (** A plan's [fly_to_overlapping_flypoint]: open the map, zoom out once
            and fly to the flypoint under the cursor, the place the player
            stands at (a Pokémon Center), until back in the overworld; fails
            when the menu there has no "Fly here". The end proof of a walk that
            ends at a Pokémon Center, as the fork's checkpoints end. *)
    | Remember_moves of { member : int; moves : Remember_move.t list }
        (** A plan's [remember_moves]: the party member in slot [member] (1 to
            6) remembers [moves], in order, through the main menu's summary (its
            moves page, A, "Remember"), each checked by its type icon before it
            is picked and in its slot after; then B back to the overworld.
            Battle prep: the battles use the move slots in the order their
            plan's [moves] gives (default slot 0, the top move, first), so the
            slot a move takes matters. *)
    | Mash_until_white_triangle of { button : button; limit_ms : int }
        (** A plan's [mash_until_white_triangle]: mash [button] (["A"] or ["B"])
            until the Levincia gym's hide-and-seek triangle shows at the top
            right; fails after [limit_ms] (default 200000 for A, 100000 for B,
            the fork's checkpoint 52). *)

  include Engine_rules.ACTION with type t := t
end

(** What an SV checkpoint promises at its end (none yet). *)
module Postconditions :
  Engine_rules.POSTCONDITIONS with type t = unit and type reads = unit

val ends_at : Action.t -> Pose.t option
(** [None]: SV actions do not declare a grid target pose. *)

val position : Postconditions.t -> Pose.t option
(** [None]: SV promises no end zone. *)

val end_place : Postconditions.t -> Postconditions.t option
(** [None]: SV checks no end-place skip signature before running events. *)

val can_change :
  Action.t Engine_rules.Event_action.t ->
  Engine_postcondition.Postcondition.result ->
  bool
(** [true]: any event may make any promise of a change. *)
