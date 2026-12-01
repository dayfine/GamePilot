type t = Walk | Run | Ride | Ride_dash | Glide | Fly
type steering = Stick | Fly_map

let steering = function
  | Fly -> Fly_map
  | Walk | Run | Ride | Ride_dash | Glide -> Stick
