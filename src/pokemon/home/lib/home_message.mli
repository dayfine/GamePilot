(** Pokémon HOME's message box ({!Home_menus.message_box}), accepted with A,
    such as the warning that Pokémon marked "?" reach fewer games once saved,
    which shows at a drop into the game's box and dims the boxes behind it until
    answered. The group is still held after the A that answers it and needs
    another A to land. GamePilot's own: the sync accepts it and drops again. *)

(** What a drop's wait saw. *)
type drop =
  | Landed  (** the group left its box and the other box holds it *)
  | Warning  (** the message box shows *)
  | Not_landed  (** neither: the group may still be held *)

type game_steps = {
  await_drop : unit -> drop;  (** Wait for the drop just pressed. *)
  drop : unit -> unit;  (** Press A: drop the held group. *)
  dismiss : unit -> bool;
      (** Press A; whether the message box is gone after it. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What {!settle_drop} reads and does in the game. *)

val max_presses : int
(** 3: As to answer one warning. *)

val max_drops : int
(** 3: the drop and two more for a group still held after a warning. *)

val settle_drop : game_steps -> what:string -> (unit, string) result
(** After a drop: answer each warning ({!max_presses} As at most, logged with
    {!accepted}), then drop a group still held again, {!max_drops} in all. An
    error ending "; Pokémon HOME left open, unsaved" when the message stays or
    shows twice for one drop; a group that never lands is the caller's check. *)

val accepted : what:string -> string
(** The log line of an accepted warning: "HOME warns that '?' Pokémon will reach
    fewer games after saving ([what]); accepted." *)

val shows_now : Effects.measurements -> bool
(** {!Home_menus.message_box}. *)

val dismiss : unit -> bool
(** A (100 ms, released 300), then whether the message box is gone 1.2 s later
    and again 0.3 s after that. *)
