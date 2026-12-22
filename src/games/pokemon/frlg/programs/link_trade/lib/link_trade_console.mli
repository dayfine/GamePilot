(** [gamepilot run frlg.link_trade --consoles LEFT,RIGHT]: both consoles held
    together ({!Live_run.Multi_hold}), then the phases in turn, both at once:
    [up] (a first frame), [desk] (to the 2F Direct Corner, {!Desk_walk}) its
    save when asked, then, unless [stop_at=desk], the trades
    ({!Live_link_trade.run_on_consoles}), the way out ({!Door_walk}) and a save
    of each game outside the Center. A failure on one console stops the other.
    Each console's watch page shows the run ({!Trade_report}); its folder keeps
    it ({!Trade_record}). *)

val run : Link_trade_setup.t -> (unit, string) result
(** The whole run. [Error] when {!Link_trade_setup.check} refuses it, a console
    is unknown or held, a daemon does not start, or a phase fails on any
    console. *)
