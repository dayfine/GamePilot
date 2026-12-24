(** The calls that send the daemon a batch of commands and follow it to its end,
    a stop or a swap: what {!Session} answers [Effects.submit], [queue], [race],
    [race_then] and [race_swap] with. All but {!queue} raise
    [Effects.Stop_requested] once the daemon sent a [stop]. *)

val submit :
  ?start_at_t_ms:float ->
  Client_connection.t ->
  Wire.command list ->
  Wire.batch_done
(** Sends the batch and pumps until its [batch_done]. *)

val queue : Client_connection.t -> Wire.command list -> unit
(** Sends the batch and returns once the daemon accepted it; its [batch_done] is
    dropped. Raises [Effects.Stop_requested] too, before it sends. *)

val race :
  Client_connection.t ->
  Wire.command list ->
  (Wire.frame -> bool) ->
  Effects.raced
(** Sends the batch and checks every frame that follows; the first on which the
    test holds cancels it (a release). *)

val race_held :
  Client_connection.t ->
  Wire.command list ->
  (Wire.frame -> bool) ->
  Effects.raced
(** As {!race}, but a stopped batch runs on, held until {!replace}. *)

val replace : Client_connection.t -> Wire.command list -> Wire.batch_done
(** Cancels the held batch into these commands, with no release, and pumps until
    their [batch_done]; with none held, {!submit}. *)

val race_to_swap :
  Client_connection.t ->
  Wire.command list ->
  stop:(Wire.frame -> bool) ->
  swap:(Wire.frame -> bool) ->
  Effects.raced_to_swap
(** As {!race} for [stop]; the first frame on which only [swap] holds leaves the
    batch running, held until {!race_swapped}. *)

val race_swapped :
  Client_connection.t ->
  Wire.command list ->
  (Wire.frame -> bool) ->
  Effects.raced
(** Cancels the held batch into these commands, with no release, and goes on as
    {!race}, frames that come before the cancel's reply included. When the test
    holds on the latest frame, and that one came after the batch was held, the
    batch is cancelled and the commands are not sent. With none held, {!race}.
*)
