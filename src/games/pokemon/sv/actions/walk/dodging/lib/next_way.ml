type dropped =
  | Before_the_flee
  | Too_old of float
  | Too_late of float
  | From_elsewhere

type news =
  | Taken of { at_ms : float; worked_out : Way_source.worked_out }
  | Dropped of dropped
  | Not_known of string

type t = {
  source : Way_source.t;
  waiting : Way_source.run option;
  fled_ms : float;
  unknown : string option;  (** why, as last said *)
  news : news list;  (** latest first *)
}

type due = Run_on | Take of Way_source.run | Lost of string | At_the_end
type heard = { due : due; estimate : Sv_place.Walk_estimate.t; next : t }

let make source =
  {
    source;
    waiting = None;
    fled_ms = Float.neg_infinity;
    unknown = None;
    news = [];
  }

let note t one = { t with news = one :: t.news }
let news t = (List.rev t.news, { t with news = [] })

let text = function
  | Taken { at_ms; worked_out = { asked_ms; start_ms } } ->
      Printf.sprintf
        "the next way at %.0f ms: %.0f late, by the picture of %.0f." at_ms
        (at_ms -. start_ms) asked_ms
  | Dropped Before_the_flee ->
      "the next way is dropped: its picture is from before the battle was over."
  | Dropped (Too_old ms) ->
      Printf.sprintf "the next way is dropped: its picture is %.0f ms old." ms
  | Dropped (Too_late ms) ->
      Printf.sprintf "the next way is dropped: it comes %.0f ms late." ms
  | Dropped From_elsewhere ->
      "the next way is dropped: the walk will not be where it begins."
  | Not_known why -> Printf.sprintf "no way known: %s." why

type verdict = Not_yet | Due | Drop of dropped

(* [between] leaves out its end: a millisecond more, and the stick held at
   [until_ms] counts. *)
let camera_pushed estimate ~t_ms ~until_ms =
  let sent = Sv_place.Walk_estimate.sticks estimate in
  Sv_motion.Sent_sticks.between sent ~from_ms:t_ms ~to_ms:(until_ms +. 1.)
  |> List.exists (fun (m : Sv_rules.Walk_args.stick_move) ->
         m.right_stick <> (0., 0.))

(* Given moves name no place they begin at. *)
let begins_there estimate (run : Way_source.run) =
  match run.stretch with
  | Moves _ -> true
  | Path path ->
      Way_start.holds estimate ~at_ms:run.worked_out.start_ms path.from

(* A way begins where the player is reckoned to be by then: the older the
   picture, the farther off. *)
let judge t estimate ~t_ms (run : Way_source.run) =
  let { Way_source.asked_ms; start_ms } = run.worked_out in
  let limits =
    Sv_motion.Loop_limits.of_delays (Sv_place.Walk_estimate.delays estimate)
  in
  let late = t_ms -. start_ms and age = t_ms -. asked_ms in
  if asked_ms < t.fled_ms then Drop Before_the_flee
  else if not (begins_there estimate run) then Drop From_elsewhere
  else if late < 0. then Not_yet
  else if age > limits.oldest_taken_ms then Drop (Too_old age)
  else if late > limits.latest_ms then Drop (Too_late late)
  else if camera_pushed estimate ~t_ms ~until_ms:t_ms then Not_yet
  else Due

let take t ~t_ms (run : Way_source.run) =
  let taken = Taken { at_ms = t_ms; worked_out = run.worked_out } in
  (Take run, note { t with waiting = None } taken)

let waiting_due t estimate ~t_ms =
  match t.waiting with
  | None -> (Run_on, t)
  | Some run -> (
      match judge t estimate ~t_ms run with
      | Not_yet -> (Run_on, t)
      | Drop why -> (Run_on, note { t with waiting = None } (Dropped why))
      | Due -> take t ~t_ms run)

let not_known t why =
  let t = if t.unknown <> Some why then note t (Not_known why) else t in
  { t with unknown = Some why }

let at_a_picture t estimate ~t_ms (answer : Way_source.answer) =
  match answer with
  | Give_up why -> (Lost why, t)
  | At_the_end -> (At_the_end, t)
  | Nothing_new -> waiting_due t estimate ~t_ms
  | Unknown why -> waiting_due (not_known t why) estimate ~t_ms
  | Run run ->
      waiting_due { t with unknown = None; waiting = Some run } estimate ~t_ms

(* The player stands: there is no start to wait for. *)
let after_a_flee t ~t_ms (answer : Way_source.answer) =
  let t = { t with fled_ms = t_ms; waiting = None } in
  match answer with
  | Run run when run.worked_out.asked_ms >= t_ms ->
      take { t with unknown = None } ~t_ms run
  | Unknown why -> (Run_on, not_known t why)
  | Run _ | Give_up _ | At_the_end | Nothing_new -> (Run_on, t)

let on t estimate (event : Way_source.event) =
  let { Way_source.answer; estimate; next } =
    Way_source.hears t.source estimate event
  in
  let t = { t with source = next } in
  let due, next =
    match event with
    | Picture m -> at_a_picture t estimate ~t_ms:m.t_ms answer
    | Battle_began _ -> (Run_on, t)
    | Fled t_ms -> after_a_flee t ~t_ms answer
  in
  { due; estimate; next }

let course t = t.source.course
let beside t = t.source.beside
let downhill t = t.source.downhill
let ground t = t.source.ground
let companions t = t.source.companions

let camera t estimate ~t_ms ~start_ms =
  let wish, source = Way_source.camera_wish t.source estimate ~t_ms ~start_ms in
  (wish, { t with source })

let camera_meanwhile t estimate ~t_ms ~start_ms =
  if Option.is_some t.waiting || camera_pushed estimate ~t_ms ~until_ms:start_ms
  then (Sv_ways.Path_sticks.As_it_is, t)
  else camera t estimate ~t_ms ~start_ms
