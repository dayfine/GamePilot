module B = Sv_readers.Box_screen

type timing = { hold_ms : int; cooldown_ms : int }

let dpad = { hold_ms = 160; cooldown_ms = 240 }
let button = { hold_ms = 480; cooldown_ms = 480 }
let box_turn = { hold_ms = 480; cooldown_ms = 800 }
let read_timeout_ms = 2_000
let settle_ms = 1_000

let timing (b : Wire.button) =
  match b with
  | Up | Down | Left | Right -> dpad
  | L | R -> box_turn
  | _ -> button

let press b =
  let t = timing b in
  Battle_press.submit
    [ Wire.press ~hold_ms:t.hold_ms ~cooldown_ms:t.cooldown_ms [ b ] ]

let view_of m : Box_party_moves.view option =
  if not (B.shown m) then None
  else
    Some
      {
        cursor = B.cursor m;
        holding = B.holding m;
        menu_open = B.action_menu_open m;
        box = B.box_number m;
        occupied = B.occupied m;
      }

let read_view () =
  Battle_press.wait_until ~timeout_ms:read_timeout_ms (fun () ->
      Option.bind (Battle_press.read_frame ()) view_of)

let box_game_steps ~log : Box_party_moves.game_steps =
  { read_view; press; settle = (fun () -> Battle_press.wait_ms settle_ms); log }

let with_probes ~picture f = Effects.with_probes (B.probes ~picture) f

let deposit ~log ~picture ~box ~row =
  with_probes ~picture (fun () ->
      Box_party_moves.deposit (box_game_steps ~log) ~box ~row)

let withdraw ~log ~picture ~box ~row ~count =
  with_probes ~picture (fun () ->
      Box_party_moves.withdraw (box_game_steps ~log) ~box ~row ~count)
