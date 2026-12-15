(* Port of the Pokémon Center exit of PokemonFRLG_Navigation.cpp. *)

module M = Menu_input

type waits = { down_ms : int; retry_mash_ms : int; tries : int; after_ms : int }

let waits =
  { down_ms = 10000; retry_mash_ms = 1000; tries = 6; after_ms = 2500 }

let down_until_fade () =
  match
    Effects.race
      [ M.hold ~hold_ms:waits.down_ms ~cooldown_ms:0 Wire.Down ]
      ~stop:Frlg_overworld.Warp_wait.faded
  with
  | Effects.Stopped _ -> true
  | Finished _ -> false

let rec tries ~log ~place n =
  if n >= waits.tries then false
  else if down_until_fade () then (
    ignore (Effects.submit [ Wire.Wait { wait_ms = waits.after_ms } ]);
    log ("Exited " ^ place ^ ".");
    true)
  else (
    log ("Failed to exit " ^ place ^ ".");
    M.mash Wire.B waits.retry_mash_ms;
    tries ~log ~place (n + 1))

let leave ~log ~place () = tries ~log ~place 0
