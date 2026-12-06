# System keyboard captures, redacted

Console B's keyboards (a name keyboard in German and Japanese and PLZA's code
keyboard, redacted to Code_keyboard's probes; SwSh's uniform number pad, the
number keyboard, redacted to Number_keyboard's), each by
`dev/reader_fixtures/redact_frame.py`, so no typed name, number or title is
kept: the keys and the probed boxes stay, everything else is flat mid-grey. In
place, the spec from `write_probe_spec.exe keyboard` (run from `src/`):

    redact_frame.py SPEC '^code_keyboard\.' IN IN
    redact_frame.py SPEC '^number_keyboard\.' IN IN

The file names say the theme: `light` or `dark`. The fixtures read the same as
from the unredacted captures.
