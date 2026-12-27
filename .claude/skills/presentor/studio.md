# Work in Studio

Run `presentor studio help` for the installed syntax and `presentor studio show relay` to find stage keys, times and clip ids. Substitute the actual talk name. Use the commands or Studio to edit. Keep the original media. If another writer changed the same value, read it again before retrying. Check the saved result.

| Request | Action |
| --- | --- |
| Retime a step | `presentor studio set relay relay/pass hold=6s`. A hold cannot shorten the motion. Change the beat length or stage speed for that. |
| Trim a voice | `presentor studio clip set relay relay/pass in=200ms out=3s` keeps that source interval. A voice uses the stage key as its id. Check the first and last word. |
| Answer a sound note | `presentor studio notes relay`. Hear the moment. Offer one clear match with `presentor studio note offer relay 1 bell`. Offer three distinct choices if the direction is open. The first plays immediately. |
| Export | `presentor deck film relay --captions --output relay.mp4`. Check sync, levels and captions. For a recording follow `doc/takes.md` in the installed package. |

For a beat, put a `SoundKind` on the visible impact. Start with `presentor sounds list`. Use cleared audio and record its source and licence. Pin a specific library sound with `presentor studio pin relay relay/pass/move@end bell` only if the beat has a pick there.

Run `presentor studio check relay`. Compare the changed passage with the surrounding steps and report what you heard. Keep private sound out of previews.
