# SwSh: Dusty Bowl to the Hammerlocke gate, what worked and what didn't

Notes from getting AutoStory across Dusty Bowl by Rotom Bike to the League staff's badge check at Hammerlocke's dragon stairs (07.03–07.09, and the badge check after them). The checkpoints up to den 2 went quickly. The last stretch, den 2 to the badge check, took about 45 console runs. In the end the badge check was finished by hand.

## What worked

- **One checkpoint per landmark.** Each landmark (a rock, a den) got its own checkpoint ending at the spot the user reached in their recording. Each one was tested on its own and the chain was joined later. Short checkpoints kept each retry under two minutes.
- **Hand recordings, straightened.** The user played the route with padbridge, and `dev/padbridge/fit_route.py` turned the recording into a standing camera turn plus 0° legs. The camera follows the bike, so only 0° legs ride straight.
- **A labelled leg sheet after every run, and a 45° survey after every miss.** `dev/padbridge/leg_sheet.py` shows the last frame of every leg; the survey turns the camera 45° at a time and shoots 8 views. Either one showed how far off a run was faster than reading logs. The user wants both after every run, not batched into a final report.
- **Dead-reckoned 2D maps.** Rebuilding each run from its stick inputs and drawing it over the recording showed where runs split, for example the −25° turn that a battle swallowed.
- **On foot for the last few steps.** The badge check fires when the player walks almost straight at the staff on the stair platform. Riding past him one body-width to either side does nothing, and riding head-on blocks the bike.

## What made the gate hard

- **Two League staff.** One stands on the stair platform between the spikes and does the badge check. The other stands on the grass in front of the arch and does nothing. Aiming at the wrong one cost several runs.
- **Battles move the player.** A wild Pokémon that charges turns the player, and after the battle the camera resets behind them. A battle right at the end of a leg swallowed the next camera turn (#1107, fixed in #1111). A battle partway through a leg restarted the whole leg, because rain hides the motion the walk used to measure the distance already ridden (#1112, fixed in #1120). The route crosses tall grass, which brings more battles.
- **The stop near the gate still spread out.** Even runs with no battle ended near, mid or far from the gate, and the heading varied by −40° to +20°. At the far stops the hiker or a spike hid the staff.
- **Matching in rain and fog.** Grey template matching (NCC, #1109) separated a landmark only from the stop where its template was cut. Multi-scale matching (#1116) helped with distance, but the staff turns between front, side and back views, and his score moved with his pose.

## What to do differently

- **Timebox a stuck checkpoint.** After about an hour, or ten runs without 3 of 4 passing, stop tuning and change the shape of the problem. Options: cut the checkpoint at a stable spot, let the user play the hard part by hand and save past it, or move on. Most of the gate time went to tuning one angle or one template after another while the cause stayed the same.
- **Fix the source of the spread before aiming.** Keep the route out of tall grass, or use a Repel, then aim on a fixed landmark from a stop that repeats.
- **Aim on things that don't turn or move,** and check that the landmark can be seen from every stop seen so far, not just the one the template came from.
- **Tune one value at a time,** and bisect it between a left miss and a right miss rather than stepping by a fixed amount.
