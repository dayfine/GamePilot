(** What the screen shows when a walk checks it between its moves. *)

(** What was seen; what a walk does then is its own. *)
type t =
  | Continue  (** The overworld, with nothing to stop for. *)
  | Talk_started  (** A story dialog or cutscene started. *)
  | Battle_started
      (** The battle the walk is to end in showed its action menu. *)
  | Battle_over
      (** A wild battle (won or fled), a call, or a dialog or evolution left
          after a win came up, and is over. *)
