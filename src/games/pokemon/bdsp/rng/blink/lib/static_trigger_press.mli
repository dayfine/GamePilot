(** The two timed [A] presses of a static trigger: the cry-dialog open and the
    final encounter confirm, each placed at a daemon-clock instant with
    {!Effects.submit_at}, renewing the input lease while it waits.

    Split out of {!Static_rng_trigger} unchanged (GamePilot's own code, not a
    fork port). *)

val fire :
  log:(string -> unit) ->
  lease_renew_ms:float ->
  open_press:bool ->
  open_t_ms:float ->
  confirm_t_ms:float ->
  Wire.batch_done
(** Waits until shortly before [open_t_ms], renewing the lease every
    [lease_renew_ms], queues the open press at [open_t_ms] when [open_press],
    then the confirm press at [confirm_t_ms], and logs both batches' timing.
    Returns the confirm batch's completion. *)
