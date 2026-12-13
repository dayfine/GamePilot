(** The catcher a plan's [roamer_catch] needs at the start of a run: no
    checkpoint of [frlg.roaming_rng] trains it ([frlg.roamer_catcher] does), so
    the pre-flight ({!Preflight}) checks it before the hunt, not only before the
    catch. GamePilot's own. *)

val of_plans : Pokemon_engine.Plan.t list -> (Need.t list, string) result
(** A {!Need.Catcher} for each [roamer_catch] event, in order, each need once (a
    bank and its catch name the same catcher). [Error] for args that do not
    decode. *)
