# Incoming Call Notification — Pixel-Perfect Design Spec

Reference: macOS FaceTime/Phone incoming call notification banner.

---

## Window

| Property | Value |
|----------|-------|
| Type | `NSPanel` with `.nonactivatingPanel`, `.fullSizeContentView` |
| Width (incoming) | **390pt** |
| Width (active call) | **440pt** |
| Height | **120pt** |
| Corner radius | **18pt** |
| Position | Top-right of screen, 8pt from right edge, 4pt below visible frame top |
| Level | `.statusBar` (floats above all) |
| Background | `NSColor(white: 0.18, alpha: 0.92)` — a nearly-opaque very dark charcoal gray. NOT vibrancy/blur. The real notification uses a solid dark background with very slight translucency. Do NOT use `NSVisualEffectView` — it produces the wrong tint. Use a simple layer background color. |
| Shadow | System shadow enabled |
| Animation | Slide in from right (0.3s easeOut), slide out to right (0.25s easeIn) |

---

## Layout Structure

Two rows stacked vertically inside the window, with padding:

```
┌─────────────────────────────────────────────────┐
│  [padding 16pt top]                             │
│  [Avatar+Badge]  [Name]          [waveform?]    │  ← Row 1 (info)
│                  [Subtitle]                     │
│  [padding 14pt between rows]                    │
│  [Btn1] [Btn2]          [DeclineBtn] [AcceptBtn]│  ← Row 2 (buttons)
│  [padding 14pt bottom]                          │
└─────────────────────────────────────────────────┘
```

| Padding | Value |
|---------|-------|
| Top | **16pt** |
| Bottom | **14pt** |
| Left | **18pt** |
| Right | **18pt** |
| Between row 1 and row 2 | **14pt** |

---

## Row 1: Caller Info

### Avatar Circle

| Property | Value |
|----------|-------|
| Diameter | **48pt** |
| Background | `NSColor(white: 0.55, alpha: 1.0)` — medium gray |
| Corner radius | 24pt (perfect circle) |
| Initials font | SF Pro, **20pt**, medium weight, white |
| Initials | First letter of first name + first letter of last name, uppercased. E.g. "JD" |

### Badge (overlaid on avatar)

| Property | Value |
|----------|-------|
| Size | **20×20pt** |
| Corner radius | **5pt** (rounded square) |
| Position | Bottom-left of avatar circle, offset: `leading: -4pt, bottom: -4pt` relative to avatar |
| FaceTime badge bg | `NSColor.systemGreen` |
| FaceTime badge icon | SF Symbol `video.fill`, 10pt, white |
| iPhone badge bg | `NSColor(white: 0.15, alpha: 1.0)` (very dark) |
| iPhone badge icon | SF Symbol `iphone`, 10pt, white |
| Teams badge bg | `NSColor(red: 0.4, green: 0.4, blue: 0.85, alpha: 1.0)` |
| Teams badge icon | SF Symbol `person.2.fill`, 9pt, white |

### Text (to the right of avatar, vertically centered)

| Property | Value |
|----------|-------|
| Spacing avatar→text | **12pt** |
| Name font | SF Pro, **15pt**, **bold**, white (`NSColor.white`) |
| Name text | Caller name in **ALL CAPS** |
| Subtitle font | SF Pro, **12pt**, regular, `NSColor(white: 1.0, alpha: 0.55)` |
| Subtitle text | "FaceTime Audio" / "From Your iPhone" / "Microsoft Teams" |
| Line spacing (name→subtitle) | **2pt** |

---

## Row 2: Buttons

All buttons are **perfect circles**.

### Button Specs

| Property | Value |
|----------|-------|
| Diameter | **48pt** |
| Corner radius | 24pt |
| Icon size | **17pt** SF Symbol, medium weight |
| Icon color | **white** |

### Button Colors

| Button | Background Color |
|--------|-----------------|
| Gray action buttons | `NSColor(white: 0.32, alpha: 1.0)` |
| Decline (red) | `NSColor(red: 0.98, green: 0.23, blue: 0.19, alpha: 1.0)` |
| Accept (green) | `NSColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1.0)` |

### Button Layout (Incoming)

4 buttons total. Left pair and right pair with a flexible spacer between them.

```
[GrayBtn1] [GrayBtn2]  ←spacer→  [RedDecline] [GreenAccept]
```

| Spacing | Value |
|---------|-------|
| Between buttons in same group | **14pt** |
| Between left group and right group | Flexible (fills remaining width) |

### Button Icons by Call Type

**FaceTime Audio:**
- Left 1: `recents` (voicemail loops icon)
- Left 2: `message.fill` (chat bubble)
- Decline: `phone.down.fill`
- Accept: `phone.fill`

**From Your iPhone:**
- Left 1: `arrowshape.turn.up.left.fill` (reply)
- Left 2: `ellipsis` (more)
- Decline: `phone.down.fill`
- Accept: `phone.fill`

**Microsoft Teams:**
- Left 1: `ellipsis`
- Left 2: `message.fill`
- Decline: `phone.down.fill`
- Accept: `phone.fill`

---

## Active Call State (after Accept)

Window widens from 390pt → 440pt (animated). Layout changes:

### Row 1 (Active)

Same avatar + text, but:
- Subtitle becomes: `"From Your iPhone  -  0:02"` (live timer)
- Waveform visualization appears on the far right of row 1

### Waveform

| Property | Value |
|----------|-------|
| Width | **110pt** |
| Height | **26pt** |
| Position | Right-aligned in row 1, vertically centered |
| Bar count | 18 bars |
| Bar width | **2.5pt** |
| Bar gap | **2.5pt** |
| Bar color | `NSColor.systemOrange` |
| Cursor color | `NSColor.systemGreen`, 2pt wide vertical line |
| Animation | Randomize bar heights every 0.15s |

### Row 2 (Active) — 5 buttons

```
[Keypad] [Video] [Mute] [More]  ←spacer→  [RedHangup]
```

| Button | Icon |
|--------|------|
| Keypad | `circle.grid.3x3.fill` |
| Video | `video.fill` |
| Mute | `mic.slash.fill` |
| More | `ellipsis` |
| Hangup | `phone.down.fill` (red) |

Spacing between active buttons: **12pt**

### Timer

- Starts at `0:00`, increments every 1 second
- Format: `M:SS` (e.g. `0:02`, `1:15`)

---

## Implementation Notes

1. **Do NOT use NSVisualEffectView** for the background. Use a plain `NSView` with `layer.backgroundColor` set to the dark charcoal color. The vibrancy effect makes it too light/blue.
2. Use transparent `NSButton` overlays on each circle for click handling.
3. Avatar initials: extract first character of each word in the name.
4. All SF Symbols must use `.medium` weight for consistency.
5. The window should be `isMovableByWindowBackground = true`.
6. Dismiss on decline/timeout slides out to the right.
7. Accept transitions to active state in-place (no dismiss + reshow).
