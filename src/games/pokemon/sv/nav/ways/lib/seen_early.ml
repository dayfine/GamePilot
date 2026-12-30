type reading = { heading : float; at_ms : float }

type t = {
  recent : reading list;  (** newest first *)
  led : reading option;  (** by enough readings, the last time it was *)
}

let nothing = { recent = []; led = None }

(* As for the landmark of the leg being run. *)
let recent_ms = 1_000.
let least_readings = 3

(* The huts go unread for up to 6.5 s on recorded walks that run to them. *)
let kept_ms = 10_000.
let within ms ~at_ms reading = at_ms -. reading.at_ms <= ms

(* Where they lead, if they are enough. *)
let led_by recent ~at_ms =
  if List.length recent < least_readings then None
  else
    Landmark_lead.middle (List.map (fun r -> r.heading) recent)
    |> Option.map (fun heading -> { heading; at_ms })

let look t ~next (look : Way_shown.t) =
  let at_ms = look.at_ms in
  match Option.bind next (fun leg -> Landmark_lead.in_picture leg look) with
  | None -> t
  | Some heading ->
      let before = List.filter (within recent_ms ~at_ms) t.recent in
      let recent = { heading; at_ms } :: before in
      let led = led_by recent ~at_ms in
      { recent; led = (if Option.is_some led then led else t.led) }

let heading t ~at_ms =
  match t.led with
  | Some led when within kept_ms ~at_ms led -> Some led.heading
  | Some _ | None -> None
