module Pokemon_action = Pokemon_action
module Postcondition_check = Postcondition_check

module Pose = struct
  include Pose

  type t = declared

  (* A zone is never checked: it holds wherever the player is. Nor is a class
     of places: the game knows the map by name only, not its kind; FireRed's
     first Fly from it is the check (the game refuses to fly indoors). *)
  let matches (pose : t) observed =
    match pose with
    | Grid grid -> grid_matches grid observed
    | Zone _ | Anywhere _ -> true
end

module Action = struct
  type t = Pokemon_action.t

  let to_string = Pokemon_action.to_string
end

module Postconditions = struct
  include Postconditions

  type reads = Postcondition_check.observed

  let check = Postcondition_check.check
end

(* A route's or ready's target, as the declared end reads it today. *)
let ends_at : Action.t -> Pose.t option = function
  | Route { target; _ } | Ready target -> Some (Grid target)
  | New_game | Game_settings | Legs _ | Step _ | Battle _ | Train _ | Heal
  | Shop _ ->
      None

let position (p : Postconditions.t) =
  Option.map (fun grid -> Pose.Grid grid) p.position

let end_place (_ : Postconditions.t) = None

(* Whether the action can make the promise of a change: a walk only moves the
   player (money only when it fights on the way), a Fly ([fly], a game
   action) and a save change nothing promised; anything else may. *)
let can_change (doing : Action.t Engine_rules.Event_action.t)
    (r : Engine_postcondition.Postcondition.result) =
  match doing with
  | Game (Route { fight_wild; fight_trainers; _ }) ->
      (fight_wild || fight_trainers) && r.change = Some Money_change
  | Game (Legs { fight_wild; _ }) -> fight_wild && r.change = Some Money_change
  | Game (Ready _ | Step _) | Named "fly" | Builtin Save -> false
  | Game (New_game | Game_settings | Battle _ | Train _ | Heal | Shop _)
  | Named _
  | Builtin (Talk | Answer _ | Scene) ->
      true
