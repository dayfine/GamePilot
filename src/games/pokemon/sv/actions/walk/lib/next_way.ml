type dropped = Before_the_flee | Too_old of float | Too_late of float

type news =
  | Taken of { at_ms : float; worked_out : Stretch_start.worked_out }
  | Dropped of dropped
  | Not_known of string

type t = {
  source : Way_source.t;
  mutable waiting : Way_source.way option;
  mutable fled_ms : float;
  mutable unknown : string option;  (** why, as last said *)
  mutable news : news list;  (** latest first *)
}

type due = Run_on | Take of Way_source.way | Lost of string

let make source =
  {
    source;
    waiting = None;
    fled_ms = Float.neg_infinity;
    unknown = None;
    news = [];
  }

let note t one = t.news <- one :: t.news

let news t =
  let news = List.rev t.news in
  t.news <- [];
  news

let text = function
  | Taken { at_ms; worked_out = { asked_ms; start_ms } } ->
      Printf.sprintf
        "the next way at %.0f ms: %.0f late, by the picture of %.0f." at_ms
        (at_ms -. start_ms) asked_ms
  | Dropped Before_the_flee ->
      "the next way is dropped: its picture is from before the battle."
  | Dropped (Too_old ms) ->
      Printf.sprintf "the next way is dropped: its picture is %.0f ms old." ms
  | Dropped (Too_late ms) ->
      Printf.sprintf "the next way is dropped: it comes %.0f ms late." ms
  | Not_known why -> Printf.sprintf "no way known: %s." why

(* A way begins where the player is reckoned to be by then: the older the
   picture, the farther off. *)
type limits = { oldest_ms : float; latest_ms : float }

let limits = { oldest_ms = 3_500.; latest_ms = 300. }

type verdict = Not_yet | Due | Drop of dropped

let camera_turns (asked : Way_source.asked) =
  let now = asked.t_ms in
  Sent_sticks.between asked.sent ~from_ms:now ~to_ms:(now +. 1.)
  |> List.exists (fun (m : Sv_rules.Walk_args.stick_move) ->
         m.right_stick <> (0., 0.))

let judge t (asked : Way_source.asked) (way : Way_source.way) =
  let { Stretch_start.asked_ms; start_ms } = way.worked_out in
  let late = asked.t_ms -. start_ms and age = asked.t_ms -. asked_ms in
  if asked_ms < t.fled_ms then Drop Before_the_flee
  else if late < 0. then Not_yet
  else if age > limits.oldest_ms then Drop (Too_old age)
  else if late > limits.latest_ms then Drop (Too_late late)
  else if camera_turns asked then Not_yet
  else Due

let waiting_due t (asked : Way_source.asked) way =
  match judge t asked way with
  | Not_yet -> Run_on
  | Drop why ->
      t.waiting <- None;
      note t (Dropped why);
      Run_on
  | Due ->
      t.waiting <- None;
      note t (Taken { at_ms = asked.t_ms; worked_out = way.worked_out });
      Take way

let not_known t why =
  if t.unknown <> Some why then note t (Not_known why);
  t.unknown <- Some why

let ask t (asked : Way_source.asked) =
  let waiting () =
    Option.fold ~none:Run_on ~some:(waiting_due t asked) t.waiting
  in
  match t.source asked with
  | Give_up why -> Lost why
  | Nothing_new -> waiting ()
  | Unknown why ->
      not_known t why;
      waiting ()
  | Run way ->
      t.unknown <- None;
      t.waiting <- Some way;
      waiting ()

let battle_begins t (asked : Way_source.asked) =
  let (_ : Way_source.answer) = t.source { asked with in_battle = true } in
  ()

let battle_over t (asked : Way_source.asked) =
  t.fled_ms <- asked.t_ms;
  t.waiting <- None;
  match t.source asked with
  | Run { moves; worked_out } when worked_out.asked_ms >= t.fled_ms ->
      t.unknown <- None;
      note t (Taken { at_ms = asked.t_ms; worked_out });
      Some moves
  | Unknown why ->
      not_known t why;
      None
  | Run _ | Give_up _ | Nothing_new -> None
