type t = { mutable position : int }

let create () = { position = 0 }
let position t = t.position
let menu_follow_ms = 3_200

let acted t ~menu_followed =
  t.position <- (if t.position = 0 && menu_followed then 1 else 0)

let action_menu () =
  Option.bind (Battle_press.read_frame ()) Sv_readers.Battle_menu.read

let acted_then_watch t =
  let menu_followed =
    t.position = 0
    && Option.is_some
         (Battle_press.wait_until ~timeout_ms:menu_follow_ms action_menu)
  in
  acted t ~menu_followed
