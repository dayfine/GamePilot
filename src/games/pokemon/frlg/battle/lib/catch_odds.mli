(** Gen 3 catch odds: the chance one ball catches, as pret pokefirered's
    [Cmd_handleballthrow] (src/battle_script_commands.c) works it out, in its
    integer arithmetic, and the highest HP that already gives a catch rate's
    best HP term, the HP a catch need not chip below. GamePilot's own: the fork
    has no catch odds. Pure. *)

(** The foe's major status, as the catch odds count it. *)
type status =
  | No_status  (** ×1. *)
  | Asleep_or_frozen  (** ×2. *)
  | Poisoned_burned_or_paralysed  (** ×15/10. *)

val ball_multiplier : string -> int option
(** The ball's multiplier ×10, by slug: ["poke-ball"], ["luxury-ball"] and
    ["premier-ball"] 10, ["great-ball"] and ["safari-ball"] 15, ["ultra-ball"]
    20; [None] for a ball whose multiplier depends on the battle (Net, Nest,
    Timer...) or that always catches (Master). *)

val hp_term : catch_rate:int -> ball:int -> hp:int -> max_hp:int -> int
(** [(catch_rate * ball / 10) * (3 * max_hp - 2 * hp) / (3 * max_hp)]: the odds
    before status, integer, left to right. [ball] as {!ball_multiplier}. *)

val odds : catch_rate:int -> ball:int -> hp:int -> max_hp:int -> status -> int
(** {!hp_term} with the status applied: sleep and freeze ×2, poison, burn and
    paralysis ×15/10 (integer). *)

val shake_threshold : int -> int option
(** [1048560 / Sqrt(Sqrt(16711680 / odds))] with the BIOS's integer [Sqrt]: a
    shake holds when a 16-bit random number is below it. [None] above 254 odds:
    a sure catch with no shake. *)

val probability :
  catch_rate:int -> ball:int -> hp:int -> max_hp:int -> status -> float
(** One ball's chance to catch: [(shake / 65536) ^ 4], four shakes; [1.0] for a
    sure catch, [0.0] for zero odds. *)

val best_hp : catch_rate:int -> ball:int -> max_hp:int -> int
(** The highest HP, [1] to [max_hp], whose {!hp_term} equals the term at 1 HP:
    chipping below it never raises the odds. *)

val best_hp_ratio : catch_rate:int -> ball:int -> max_hp:int -> float
(** {!best_hp} over [max_hp]. For catch rate 3 (Ho-Oh, Lugia, Mewtwo) with a ×10
    ball it is half the HP: 1 HP is no better than 50%. *)
