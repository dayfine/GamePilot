(** Sends the readers' pictures to the daemon. *)

val upload :
  cast:Octopath0_readers.Party_cast.t ->
  (Octopath0_readers.Screen_template.names, string) result
(** Uploads every {!Octopath0_readers.Screen_template.t} of the cast from the
    repo's assets and returns how a probe names each; an error names the missing
    file. *)
