type showing = { fade : Screen_state.Fade.t; dialog : bool; battle : bool }

let nothing =
  { fade = Screen_state.Fade.No_fade; dialog = false; battle = false }

type settle = { seen : bool; showing : showing; quiet_ms : float }
type watch = { since_ms : float; last : showing; seen_at : float option }

let start ~t_ms = { since_ms = t_ms; last = nothing; seen_at = None }

(* The quiet is the time since what shows last changed, from the wait's
   start. A choice box reads as the dialog box under it. *)
let see w ~t_ms s =
  let since_ms = if s = w.last then w.since_ms else Float.max w.since_ms t_ms in
  { since_ms; last = s; seen_at = Some t_ms }

let judge w =
  match w.seen_at with
  | None -> { seen = false; showing = nothing; quiet_ms = 0. }
  | Some t ->
      {
        seen = true;
        showing = w.last;
        quiet_ms = Float.max t w.since_ms -. w.since_ms;
      }

let quiet s ~quiet_ms =
  s.seen && s.showing = nothing && s.quiet_ms >= float_of_int quiet_ms

let names s =
  let fade =
    match s.fade with
    | Screen_state.Fade.No_fade -> []
    | Black -> [ "black fade" ]
    | White -> [ "white fade" ]
  in
  fade
  @ (if s.dialog then [ "dialog box" ] else [])
  @ if s.battle then [ "battle started" ] else []

let ms_per_s = 1000.

let describe s =
  if not s.seen then "no frame seen"
  else
    let what =
      match names s.showing with [] -> "nothing" | l -> String.concat ", " l
    in
    Printf.sprintf "%s showing (quiet %.1f s)" what (s.quiet_ms /. ms_per_s)

let after_battle_quiet_ms = 1000
let battle_exit_timeout_ms = 10_000

let showing_of m =
  let f = Frlg_readers.Screen_facts.of_measurements m in
  { fade = f.fade; dialog = f.dialog; battle = f.battle }

let wait ~quiet_ms ~timeout_ms =
  Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
      let w = ref (start ~t_ms:(Effects.now ())) in
      let at_rest (m : Effects.measurements) =
        w := see !w ~t_ms:m.t_ms (showing_of m);
        quiet (judge !w) ~quiet_ms
      in
      ignore (Effects.await ~timeout_ms at_rest);
      judge !w)
