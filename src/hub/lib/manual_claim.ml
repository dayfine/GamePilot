module R = Console_claim.Claim_record

type takeable = Session of string | Free

let held_by (h : R.holder) =
  Printf.sprintf "%s %s (%s)" (R.kind_name h.kind) h.id h.owner

let takeable console (state : Console_claim.Claim.state) =
  match state with
  | Held { holder = { kind = R.Run; _ } as h; _ } ->
      Error
        (Printf.sprintf "console %s is held by %s: stop it to drive by hand"
           console (held_by h))
  | Held { holder = { kind = R.Session; daemon = None; _ }; _ } ->
      Error ("console " ^ console ^ "'s session has no daemon up; try again")
  | Held { holder = { kind = R.Session; id; _ }; _ } -> Ok (Session id)
  | Held_unread e -> Error ("console " ^ console ^ " is held: " ^ e)
  | Free -> Ok Free

type daemon = Up of R.daemon | Not_up | Other_holder

let daemon ~session (state : Console_claim.Claim.state) =
  match state with
  | Held { holder = { kind = R.Session; id; daemon = Some d; _ }; _ }
    when id = session ->
      Up d
  | Held { holder = { kind = R.Session; id; daemon = None; _ }; _ }
    when id = session ->
      Not_up
  | Free | Held_unread _ -> Not_up
  | Held _ -> Other_holder
