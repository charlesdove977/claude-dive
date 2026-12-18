# Changes to DeskDive

Claude Dive builds DeskDive from commit `bea062db9e93bc136875e3a00cb411fd57bcabb8` with
`patches/deskdive.patch`. Each changed file says so at the top, as the Apache
License asks.

| File | Change |
| --- | --- |
| `src/control/owner.rs` | The hand leaving the mouse after Confirm is not a takeover. Clicks, keys, scrolling and later movement still are. Return confirms a review. |
| `src/control/owner/review.rs` | Marks when a review is open, and passes on where the action lands. |
| `src/control/gate.rs` | Before a confirmed action, checks the window in front and the spot being clicked, instead of cancelling on any changed pixel. Targets that still have to be found keep the original strict check. |
| `src/control/work.rs` | Uses the same check. |
| `src/desktop/mod.rs` | Names the confirming Return and tracks whether a review is open. |
| `src/desktop/macos/monitor.rs` | During a review, catches a plain Return so it does not also reach the app behind. |
| `src/mcp.rs`, `src/control/mod.rs` | For a host program that opts in: it can pass on the user's own approval or pause, and receives what is typed into the bar. These are not tools, so no model can call them. |
| `src/interactive.rs` | Handles the new event for typed text. |
| `src/ui_copy.rs` | The bar says "Ask Claude Dive to do something...". |
| `src/overlay/bar.rs` (new), `src/overlay/mod.rs` | For a host program that opts in with `DESKDIVE_BAR_FILE`: the Pill can be moved and shown in three sizes, kept in that file. A review, a pause, typing and the stopped state always get the full Pill, and Stop is always shown while an action runs. Includes tests. |
| `src/overlay/layout.rs`, `src/overlay/render.rs` | The layout carries the size buttons, which are drawn as − and +. |
| `src/overlay/native.rs` | Applies the chosen size and spot, and handles a press being let go. A press on the Mini dot opens the Pill instead of starting to type. |
| `src/overlay/macos/appkit.rs` | The Pill follows a drag and reports the press being let go. Presses still act the moment they land, so Stop is never delayed. |
| `tests/host_suite.rs` (new), `tests/mcp_suite.rs`, `tests/control_suite.rs` | Tests for the above. One test that expected a single changed pixel to cancel now expects the opposite. |

Everything in `src/`, and `install.sh`, is Claude Dive's own code.
