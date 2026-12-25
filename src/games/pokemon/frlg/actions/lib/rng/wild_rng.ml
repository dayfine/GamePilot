module CR = Pokemon_catch.Catch_runner
module Shiny = Frlg_readers.Shiny_encounter_reader

type summary_reading = Star of string | No_star of string option
type miss_catch = { reading : summary_reading; battle : CR.summary }

type policy_catch_steps = {
  find_encounter : unit -> bool;
  detect_shiny : (unit -> Shiny.reading) option;
  on_miss : party:int -> miss_catch option;
  leave_shiny : unit -> string option;
  catch_battle : unit -> CR.outcome;
  finish_catch : Capture.destination -> bool;
  hand_over : string -> unit;
}

type game_steps = {
  catch : Capture_plan.t -> party:int -> Capture.result;
  policy_catch : policy_catch_steps option;
  summary_at : int -> summary_reading;
  keep_plain : bool;
  log : string -> unit;
  show_counters : Wire.Watch.counter list -> unit;
}

type end_ =
  | Shiny
  | Plain_kept
  | Star_in_doubt
  | Not_shiny
  | Not_shiny_intro
  | Shiny_not_kept of string
  | Catch_paused of string
  | Capture_ended of Capture.end_
  | Party_full
  | Shiny_needs_takeover of string
  | Shiny_lost of string

type result = { end_ : end_; capture : Capture.result option }

let synthetic_capture (plan : Capture_plan.t) (summary : CR.summary) :
    Capture.result =
  let species =
    match plan.target with Species s -> Some s | Uncaught _ -> None
  in
  {
    end_ = All_caught;
    encounters = 1;
    balls_thrown = summary.balls_thrown;
    caught = [ { species; destination = Party } ];
  }

let watch_counters ~attempt ~total ~phase : Wire.Watch.counter list =
  [
    Wire.Watch.counter "attempt" (Printf.sprintf "%d/%d" attempt total);
    Wire.Watch.counter "phase" phase;
  ]

let report game_steps ~attempt ~total phase =
  game_steps.show_counters (watch_counters ~attempt ~total ~phase)

(* The capture with its last catch named as its summary read: the RNG may
   land on another slot of the table. *)
let caught_as (cap : Capture.result) species =
  let last = List.length cap.caught - 1 in
  {
    cap with
    caught =
      List.mapi
        (fun i (c : Capture.catch) ->
          if i = last then { c with Capture.species = Some species } else c)
        cap.caught;
  }

(* keep_plain keeps a catch only when its name read as the target's: an unread
   one may be another slot of the table. *)
let keeps_plain game_steps (plan : Capture_plan.t) = function
  | Some species -> game_steps.keep_plain && plan.target = Species species
  | None ->
      if game_steps.keep_plain then
        game_steps.log "The plain catch's species did not read: not kept.";
      false

let judge ?(read_shiny = false) game_steps (plan : Capture_plan.t) ~attempt
    ~total cap reading =
  let kept end_ phase species =
    report game_steps ~attempt ~total phase;
    { end_; capture = Some (caught_as cap species) }
  in
  match reading with
  | Star species -> kept Shiny "shiny" species
  | No_star read when keeps_plain game_steps plan read ->
      let end_, phase =
        if read_shiny then (Star_in_doubt, "star in doubt")
        else (Plain_kept, "plain kept")
      in
      kept end_ phase (Capture_plan.target_name plan.target)
  | No_star _ -> { end_ = Not_shiny; capture = Some cap }

let confirm_summary ?read_shiny game_steps plan ~attempt ~total ~party cap =
  report game_steps ~attempt ~total "summary";
  judge ?read_shiny game_steps plan ~attempt ~total cap
    (game_steps.summary_at (party + 1))

(* What the intro check said: no check, a miss (with its calibration catch), or
   maybe a shiny (Shiny or Unknown: either may be the target, so it is never
   reset away). *)
type intro =
  | Unchecked
  | Missed of miss_catch option
  | Not_kept of string
  | Maybe_shiny of Shiny.verdict

let maybe_shiny ~label game_steps (pc : policy_catch_steps) verdict =
  match pc.leave_shiny () with
  | None -> Maybe_shiny verdict
  | Some species ->
      game_steps.log
        (Printf.sprintf
           "%s: the foe is %s, which this hunt does not keep: not caught." label
           species);
      Not_kept species

let check_intro ~label game_steps ~attempt ~total ~party
    (pc : policy_catch_steps) =
  match pc.detect_shiny with
  | None -> Unchecked
  | Some detect ->
      report game_steps ~attempt ~total "encounter";
      let reading = detect () in
      game_steps.log (label ^ ": " ^ Shiny.format_reading reading);
      if reading.verdict = Shiny.Not_shiny then Missed (pc.on_miss ~party)
      else maybe_shiny ~label game_steps pc reading.verdict

(* Why a possible shiny's catch did not get it. *)
let lost_reason = function
  | CR.Paused { reason; _ } -> Some ("the catch paused: " ^ reason)
  | CR.Failed { reason; _ } -> Some ("the catch failed: " ^ reason)
  | CR.No_balls _ -> Some "the bag has no ball for it"
  | CR.Foe_ended _ -> Some "the battle ended without a catch"
  | CR.Foe_fainted _ -> Some "the battle ended with no nickname question"
  | CR.Got_away _ -> Some "we ran from the battle"
  | CR.Caught _ -> None

let out_of_balls = function CR.No_balls _ -> true | _ -> false

let hand_over (pc : policy_catch_steps) reason =
  pc.hand_over reason;
  { end_ = Shiny_needs_takeover reason; capture = None }

let finish_policy_catch game_steps (pc : policy_catch_steps) plan ~attempt
    ~total ~party ~intro summary =
  match (pc.finish_catch Party, intro) with
  | true, _ ->
      let read_shiny = intro = Maybe_shiny Shiny.Shiny in
      confirm_summary ~read_shiny game_steps plan ~attempt ~total ~party
        (synthetic_capture plan summary)
  | false, Maybe_shiny _ ->
      hand_over pc "caught, but the dialogs after it did not end"
  | false, _ ->
      let failed = Capture.Failed "post-catch dialog did not return" in
      { end_ = Capture_ended failed; capture = None }

let policy_catch_end game_steps pc plan ~attempt ~total ~party ~intro = function
  | CR.Caught summary ->
      finish_policy_catch game_steps pc plan ~attempt ~total ~party ~intro
        summary
  | CR.Paused { reason; _ } -> { end_ = Catch_paused reason; capture = None }
  | CR.No_balls _ ->
      { end_ = Capture_ended (Out_of_balls None); capture = None }
  | CR.Foe_ended _ ->
      { end_ = Capture_ended (Failed "foe ended battle"); capture = None }
  | CR.Foe_fainted _ ->
      { end_ = Capture_ended (Failed "foe fainted"); capture = None }
  | CR.Got_away _ ->
      { end_ = Capture_ended (Failed "ran from the battle"); capture = None }
  | CR.Failed { reason; _ } ->
      { end_ = Capture_ended (Failed reason); capture = None }

(* A possible shiny the catch could not finish is tried again: the next
   attempt resets and times the same target. With no ball left, the next would
   end the same: it stays on the screen, for a person. *)
let after_catch game_steps pc plan ~attempt ~total ~party intro outcome =
  match (intro, lost_reason outcome) with
  | Maybe_shiny _, Some reason when out_of_balls outcome -> hand_over pc reason
  | Maybe_shiny _, Some reason ->
      game_steps.log
        ("The shiny was lost (" ^ reason ^ "): the next attempt resets for it.");
      { end_ = Shiny_lost reason; capture = None }
  | _ ->
      policy_catch_end game_steps pc plan ~attempt ~total ~party ~intro outcome

(* A miss resets, whatever its calibration catch was, unless keep_plain is on
   and the catch is a shiny of any species, or a plain one of the target's. *)
let after_miss game_steps plan ~attempt ~total caught =
  let missed = { end_ = Not_shiny_intro; capture = None } in
  match caught with
  | Some { reading; battle } when game_steps.keep_plain -> (
      let cap = synthetic_capture plan battle in
      let r = judge game_steps plan ~attempt ~total cap reading in
      match r.end_ with Shiny | Plain_kept -> r | _ -> missed)
  | _ -> missed

let run_policy_catch ~label game_steps (pc : policy_catch_steps)
    (plan : Capture_plan.t) ~attempt ~total ~party =
  report game_steps ~attempt ~total "reset";
  if not (pc.find_encounter ()) then
    { end_ = Capture_ended No_encounter; capture = None }
  else
    match check_intro ~label game_steps ~attempt ~total ~party pc with
    | Missed caught -> after_miss game_steps plan ~attempt ~total caught
    | Not_kept species -> { end_ = Shiny_not_kept species; capture = None }
    | (Unchecked | Maybe_shiny _) as intro ->
        report game_steps ~attempt ~total "catch";
        after_catch game_steps pc plan ~attempt ~total ~party intro
          (pc.catch_battle ())

let run_legacy game_steps (plan : Capture_plan.t) ~attempt ~total ~party =
  report game_steps ~attempt ~total "reset";
  let r = game_steps.catch plan ~party in
  match r.end_ with
  | All_caught ->
      let shown = max attempt r.encounters in
      confirm_summary game_steps plan ~attempt:shown ~total ~party r
  | e -> { end_ = Capture_ended e; capture = Some r }

let run_attempt ~label game_steps (plan : Capture_plan.t) ~attempt ~total ~party
    =
  match game_steps.policy_catch with
  | Some pc -> run_policy_catch ~label game_steps pc plan ~attempt ~total ~party
  | None -> run_legacy game_steps plan ~attempt ~total ~party

let is_miss = function
  | Not_shiny | Not_shiny_intro | Shiny_not_kept _ | Shiny_lost _ -> true
  (* Foe ended the battle (e.g. Roar/Whirlwind on Route 7): reset and retry the
     next attempt, matching PA/CC's WildRng loop. *)
  | Capture_ended (Failed "foe ended battle") -> true
  | _ -> false

(* A blind walk now and then ends a tile off the grass, where Sweet Scent finds
   nothing; the next attempt resets and walks again. Two in a row is a wrong
   spot or party order, and ends the run. *)
let is_first_empty ~last = function
  | Capture_ended Capture.No_encounter as e -> last <> Some e
  | _ -> false

let run ?(label = "Wild RNG") ?attempt ?total game_steps (plan : Capture_plan.t)
    ~party =
  if party >= Capture.party_size then { end_ = Party_full; capture = None }
  else
    let max_attempts = max 1 plan.max_encounters in
    let base = Option.value ~default:1 attempt in
    let shown_total = Option.value ~default:max_attempts total in
    let rec loop ?last n =
      let shown = base + n - 1 in
      let r =
        run_attempt ~label game_steps plan ~attempt:shown ~total:shown_total
          ~party
      in
      let again = is_miss r.end_ || is_first_empty ~last r.end_ in
      if again && n < max_attempts then loop ~last:r.end_ (n + 1) else r
    in
    loop 1

let caught_instead (plan : Capture_plan.t) r =
  match (plan.target, r.end_, r.capture) with
  | Species target, Shiny, Some cap -> (
      match List.rev cap.caught with
      | { Capture.species = Some caught; _ } :: _ when caught <> target ->
          Some caught
      | _ -> None)
  | _ -> None

let failure_code = function
  | Shiny | Plain_kept | Star_in_doubt -> None
  | Not_shiny -> Some "wild_rng_not_shiny"
  | Not_shiny_intro -> Some "wild_rng_not_shiny_intro"
  | Shiny_not_kept _ -> Some "wild_rng_shiny_not_kept"
  | Catch_paused _ -> Some "wild_rng_catch_paused"
  | Capture_ended e -> Some ("wild_rng_" ^ Capture.end_name e)
  | Party_full -> Some "wild_rng_party_full"
  | Shiny_needs_takeover _ -> Some Pokemon_engine.needs_takeover_code
  | Shiny_lost _ -> Some "wild_rng_shiny_lost"

let needs_takeover = function Shiny_needs_takeover _ -> true | _ -> false

let message r =
  match r.end_ with
  | Shiny -> "Wild RNG: the catch is shiny."
  | Plain_kept -> "Wild RNG: the catch is PLAIN, not shiny; kept (keep_plain)."
  | Star_in_doubt ->
      "Wild RNG: the catch is kept, but its intro read as SHINY and its \
       summary shows no star: look at the summary."
  | Not_shiny -> "Wild RNG: the catch is not shiny: the RNG missed its target."
  | Not_shiny_intro -> "Wild RNG: battle intro was not shiny; skipped catch."
  | Shiny_not_kept species ->
      "Wild RNG: a possible shiny " ^ species
      ^ " was left: this hunt does not keep it."
  | Catch_paused reason -> "Wild RNG: catch paused for user: " ^ reason ^ "."
  | Capture_ended e -> "Wild RNG: the capture ended " ^ Capture.end_name e ^ "."
  | Party_full ->
      "Wild RNG: the party is full; the catch's summary needs a slot."
  | Shiny_needs_takeover why -> "Wild RNG: shiny left for a person: " ^ why
  | Shiny_lost why -> "Wild RNG: the last attempt's shiny was lost: " ^ why
