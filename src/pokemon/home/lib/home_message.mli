(** Pokémon HOME's message box ({!Home_menus.message_box}), accepted with A,
    such as the warning that Pokémon marked "?" reach fewer games once saved,
    which shows at a drop into the game's box and dims the boxes behind it until
    answered. The group is still held after the A that answers it and needs
    another A to land. GamePilot's own: the sync accepts it and drops again. A
    drop of Pokémon the game can't take shows HOME's refusal in the same box
    instead (無法..., "can't be sent to this software"), the group held: the
    caller answers it ({!Group_move}). *)

(** What a drop's wait saw. *)
type drop =
  | Landed  (** the group left its box and the other box holds it *)
  | Warning  (** the message box shows, not the refusal *)
  | Refused  (** the message box shows HOME's refusal ({!refused}) *)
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

(** How a drop settled. *)
type settled =
  | Settled
      (** landed, or not: a group that never lands is the caller's check *)
  | Refused_held
      (** HOME's refusal shows, no A pressed yet, the group still held *)

val settle_drop : game_steps -> what:string -> (settled, string) result
(** After a drop: a refusal is [Refused_held] at once, with no A; each warning
    is answered ({!max_presses} As at most, {!accepted}) and a still-held group
    dropped again, {!max_drops} in all. Errors end "; Pokémon HOME left open,
    unsaved"; a group that never lands is the caller's check. *)

val accepted : what:string -> string
(** The log line of an accepted warning: "HOME warns that '?' Pokémon will reach
    fewer games after saving ([what]); accepted." *)

val shows_now : Effects.measurements -> bool
(** {!Home_menus.message_box}. *)

val probes : Effects.template_hash -> Wire.probe_spec list
(** The refusal's probe, with its text's template (無法, "cannot"). *)

val refused : Effects.measurements -> bool
(** The message box's first line holds 無法, as both of HOME's refusals do: of one
    Pokémon and of a group holding one. Read while the box shows. HOME's
    Traditional Chinese text only: in another language a refusal does not read,
    and a drop falls back to the '?' warning's path. *)

val max_refusal_score : float
(** 0.1. *)

val message : Effects.measurements -> drop
(** What a message box after a drop is: [Refused] or [Warning]. *)

val dismiss : unit -> bool
(** A (100 ms, released 300), then whether the message box is gone 1.2 s later
    and again 0.3 s after that. *)
