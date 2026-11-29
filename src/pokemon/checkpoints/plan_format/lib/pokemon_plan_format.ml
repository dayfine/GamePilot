module T = Pokemon_rules

let pose_of_plan = Pose_decode.declared
let start_of_plan = Pose_decode.start
let action_of_plan = Pokemon_action_decode.decoder
let postconditions_of_plan = Postcondition_decode.postconditions
