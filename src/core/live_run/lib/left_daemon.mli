(** The daemon a holder that died without releasing its console left running
    (docs/design/Console-Watch-Session.md, "Orphans and crashes"), ended when
    the next holder takes the console so it does not keep the controller board,
    the capture card and the ports. Daemons started with [--holder-pid] end
    themselves; this catches the rest. A PID the system gave to another program
    since is never touched: only a [gamepilot_daemon] is ended. *)

val to_end :
  command_of:(int -> string option) ->
  Console_claim.Claim_record.holder option ->
  int option
(** The PID to end: the left-behind holder's daemon, when [command_of] names it
    [gamepilot_daemon] (with or without [.exe]). *)

val end_left : Console_claim.Claim.held -> unit
(** Ends the daemon {!Console_claim.Claim.left_behind} names, if {!to_end} says
    so ({!Open_files.command_of}, {!Console_stop.end_process}), saying so. *)
