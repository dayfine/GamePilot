module Actions = Octopath0_actions
module Readers = Octopath0_readers

let ( let* ) = Result.bind
let ms_a_minute = 60_000.
let party = Farm_party.recorded
let members = Farm_party.members party

let rest ~log ~names ~picture () =
  let steps =
    Actions.Ship_healing.live_game_steps ~log ~party:members ~picture
  in
  Effects.with_probes (Readers.Ship_menu.probes ~names ~picture) (fun () ->
      Actions.Ship_healing.heal ~setup:(Farm_party.setup party) steps)

let fight ~log ~names ~picture () =
  let steps =
    Actions.Game_screen.live_game_steps ~log
      (Readers.Battle_screen.read ~party:members)
  in
  Effects.with_probes (Readers.Battle_screen.probes ~names ~picture) (fun () ->
      Octopus_battle.fight ~party steps)

let game_steps ~log ~picture ~tile =
  let* names = Actions.Template_upload.upload () in
  let* walks = Actions.Island_trip.load_walks () in
  let on_the_field f () =
    Effects.with_probes (Readers.Field_place.probes ~names ~picture) f
  in
  let trip = Actions.Island_trip.live_game_steps ~log in
  let started = Effects.now () in
  let show goal progress =
    let minutes = (Effects.now () -. started) /. ms_a_minute in
    Watch_report.counters (Farm_counters.rows ~minutes goal progress)
  in
  let restart = Actions.Game_restart.live_game_steps ~log ~picture ~tile in
  Ok
    {
      Money_farm.rest = rest ~log ~names ~picture;
      find_battle =
        on_the_field (fun () -> Actions.Island_trip.to_octopus trip walks);
      fight = fight ~log ~names ~picture;
      return_to_ship =
        on_the_field (fun () -> Actions.Island_trip.to_ship trip walks);
      reset = on_the_field (fun () -> Actions.Game_restart.run restart);
      log;
      show;
    }
