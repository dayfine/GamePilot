module Pose = Engine_rules.Zone_pose

module Action = struct
  type t = Opening_movie

  let to_string Opening_movie = "opening_movie"
end

module Postconditions = struct
  type t = unit
  type reads = unit

  let check () () = []
  let to_lines () = []
end

let ends_at _ = None
let position () = None
let end_place () = None
