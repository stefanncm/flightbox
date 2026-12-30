# Flightbox

A floating recorder for people who make tweaks. Tap the circle: iOS films the screen, and Flightbox writes down everything
that moves, comes, goes or changes its colour or glass, in SpringBoard, in the open app and in iOS's helpers (share sheet,
search, the page of a screenshot). Tap again and the report is copied. iOS 15.0 - 17.3.1, Dopamine rootless and RootHide.

The report has class names, places, sizes and colours, your taps and swipes, and what is written on buttons, tabs and menus.
Messages, notifications, text fields, keyboards and the passcode are left out.

Source for Sileo: https://stefanncm.github.io/flightbox/

## Adding to the report from your own tweak

Through `NSNotificationCenter`, in the same process. Nothing has to be linked, and nothing happens when Flightbox isn't there.

| Name | Who posts it | What for |
| --- | --- | --- |
| `com.stefanncm.flightbox.began` / `.ended` | Flightbox | a recording runs in this process |
| `com.stefanncm.flightbox.look` | Flightbox | the screen was just looked at |
| `com.stefanncm.flightbox.line` | you | `object` is a line, written with the time |
| `com.stefanncm.flightbox.notes` | Flightbox | `object` is an `NSMutableString`: add how things stand |

The older app without a jailbreak is in `flightbox.jailed`.
