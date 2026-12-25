module CR = Pokemon_catch.Catch_runner

type t = On_screen of string | Gone of string

let of_outcome = function
  | CR.Paused { reason; _ } -> Some (On_screen ("the catch paused: " ^ reason))
  | Failed { reason = "battle lost" as reason; _ } -> Some (Gone reason)
  | Failed { reason; _ } -> Some (On_screen ("the catch failed: " ^ reason))
  | No_balls _ -> Some (On_screen "the bag has no ball for it")
  | Foe_ended _ -> Some (Gone "the battle ended without a catch")
  | Foe_fainted _ -> Some (Gone "the battle ended with no nickname question")
  | Got_away _ -> Some (Gone "we ran from the battle")
  | Caught _ -> None
