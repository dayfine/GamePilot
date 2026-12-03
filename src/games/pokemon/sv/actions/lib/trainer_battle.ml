module BS = Pokemon_battle.Battle_script
module SB = Pokemon_battle.Scripted_battle

let default_move_slots = [ 0; 2; 3; 1 ]
let default_max_menus = 60
let default_send_ins = List.init 5 (fun i -> { BS.slot = i + 1; then_ = None })

let default_script : unit BS.t =
  BS.make ~send_ins:default_send_ins ~max_menus:default_max_menus
    (Attack { slots = default_move_slots; target = Default; backups = [] })

let finish ~log = function
  | SB.Over summary ->
      log ("SV trainer battle: " ^ SB.describe (SB.Over summary));
      Ok ()
  | SB.Failed { why; summary } ->
      Error
        (Printf.sprintf "SV trainer battle: %s"
           (SB.describe (SB.Failed { why; summary })))

let run ~picture ~log () =
  Effects.with_probes (Battle_steps.probes ~picture) (fun () ->
      let steps = Battle_steps.make ~log () in
      finish ~log (SB.run ~log steps default_script))
