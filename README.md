# WindowManager

**WindowManager** (`com.johannessarpola.windowmanager`) is a native macOS menu bar utility built in Swift 6 (`macOS 14+`, zero external dependencies) that combines fluid, modifier-encoded two-finger trackpad swipe window snapping with deterministic, Stage Manager–aware multi-window workspace presets.

---

## Requirements

- **macOS 14.0 (Sonoma) or newer**
- **Swift 6.0 toolchain** (Xcode 16+ or Command Line Tools)
- **macOS Accessibility permission** (required for reading/resizing windows via `AXUIElement` and capturing trackpad gesture chords via `CGEventTap`)

---

## Installation (`make install`)

Build the release `.app` bundle, ad-hoc sign it, and install it:

```sh
make install
```

- **Install location**: Automatically installs to `/Applications/WindowManager.app` when writable by your user account, or `~/Applications/WindowManager.app` on non-admin/managed Macs (no `sudo` required, and natively indexed by Spotlight and Finder).
- **Custom destination**: Override `INSTALL_DIR` if needed:
  ```sh
  sudo make install INSTALL_DIR=/Applications
  ```
- **Launch the installed app**:
  ```sh
  open ~/Applications/WindowManager.app
  # or if installed system-wide:
  open -a WindowManager
  ```
- **Start automatically at login (optional)**:
  Open **System Settings → General → Login Items & Extensions**, click **+** under *Open at Login*, and select `WindowManager.app`.
- **Uninstall**:
  ```sh
  make uninstall
  ```

---

## First-Time Setup & MacBook Top Bar UI

WindowManager runs as a lightweight menu bar utility (`LSUIElement = true`), so it intentionally does **not** clutter your Dock or `⌘Tab` app switcher.

### Finding the Top-Bar UI on a MacBook
1. Look at the **top-right macOS menu bar** for the window-on-rectangle icon (`macwindow.on.rectangle`).
2. **First launch**: If Accessibility permission has not been granted yet, WindowManager **automatically opens its menu bar popover** directly beneath its top-bar icon showing an orange **Accessibility Permission Required** banner.
   - Click **Grant Accessibility Access**, then enable **WindowManager** in **System Settings → Privacy & Security → Accessibility** (and **Input Monitoring** if macOS prompts for it).
   - WindowManager detects the permission automatically within 2 seconds—no restart needed.
3. **Subsequent launches**: When permissions are already granted, launching `WindowManager` shows a brief **"WindowManager Active"** HUD pill above the Dock confirming the menu bar icon and trackpad listener are active.
4. **MacBook camera notch tip**: If your MacBook's right menu bar has many status icons, macOS may hide leftmost icons behind the camera notch. Hold `⌘` and drag menu bar icons to place WindowManager closer to the right edge so it stays visible at all times.

### Menu Bar Popover Tabs
Clicking the top-bar icon opens a 3-tab popover:
- **Presets**: View Slots `1–9`, click **Save Current Layout to Slot N**, **Apply (`⌥⇧N`)**, **Update (`⌥⇧⌘N`)**, rename presets inline (pencil icon), or delete slots. Also displays a live **Stage Manager On / Standard Desktop** status badge in the header.
- **Guide**: Live quick-reference cheat sheet reflecting your currently configured modifier chords, swipe directions, and preset shortcuts.
- **Settings**: Customize modifier chords for `2/3`, `1/2`, `1/3`, and `1/4`, toggle **Respect Stage Manager Strip**, set a custom Stage strip width override, adjust **Window Gap (`0–24 pt`)** and **Swipe Threshold (`12–72 pt`)**, toggle **Diagonal Corner Quarters**, toggle **Launch Missing Apps on Restore**, or **Reset to Defaults**.

---

## How to Use

### 1. Trackpad Swipe Window Snapping

1. **Hover** your mouse cursor over any window you want to snap (it does not even need to be focused; if your cursor is over empty desktop or the Stage Manager sidebar, WindowManager falls back to the frontmost focused window).
2. **Hold** a modifier chord to pick the target width fraction.
3. **Swipe with two fingers** on the trackpad:
   - Underlying web pages and editors **will not scroll** while the gesture is active.
   - A translucent **floating preview overlay** shows the exact Stage-aware destination frame. You can steer your fingers mid-swipe to switch zones before releasing, or press **`Esc`** to cancel without moving the window.
4. **Lift your fingers** to snap the window into place.

#### Default Modifier Chords & Swipe Matrix

| Width Fraction | Default Chord | Swipe Left (`←`) | Swipe Right (`→`) | Swipe Up (`↑`) | Swipe Down (`↓`) | Diagonal Corners (`↖ ↗ ↙ ↘`) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Two-Thirds (`2/3`)** | `⌥⇧` (`Opt + Shift`) | Left `2/3` | Right `2/3` | Full Stage (`100%`) | Centered `2/3` | Corner `2/3` W × `1/2` H |
| **Half (`1/2`)** | `⌃⌥` (`Ctrl + Opt`) | Left `1/2` | Right `1/2` | Top `1/2` | Bottom `1/2` | Quarter (`1/2` W × `1/2` H) |
| **One-Third (`1/3`)** | `⌃⇧` (`Ctrl + Shift`) | Left `1/3` | Right `1/3` | **Center `1/3`** | **Restore Original Frame** | Corner `1/3` W × `1/2` H |
| **One-Fourth (`1/4`)** | `⌃⌥⇧` (`Ctrl + Opt + Shift`) | Col 1 (or Col 2 if at Col 1) | Col 4 (or Col 3 if at Col 4) | Full Stage (`100%`) | Centered `1/2` | Quarter (`1/2` W × `1/2` H) |

- **Natural Scrolling**: Automatically normalized—swiping your fingers physically right always snaps right, regardless of macOS Natural Scrolling settings.
- **Stage Manager Strip & Dock**: When Stage Manager is active and its sidebar strip is visible (`AutoHide` off), snapped frames automatically reserve space for the strip (including flipping to the right edge when your Dock is on the left).

### 2. Modifier + Window Drag Tiling

1. **Grab a window's title bar** and drag it (hold a modifier chord before dragging, or press the chord mid-drag).
2. **Move your cursor** into a drop spot on any connected display to preview the Stage-aware destination frame:
   - **`2/3` (`⌥⇧`)**: **Left `2/3`** or **Right `2/3`**
   - **`1/2` (`⌃⌥`)**: **Left `1/2`**, **Center `2/4`** (middle two quarters, leaving `1/4` on each side), or **Right `1/2`**
   - **`1/3` (`⌃⇧`)**: **Left `1/3`**, **Center `1/3`**, or **Right `1/3`**
   - **`1/4` (`⌃⌥⇧`)**: **Columns 1–4** across the display
   - **Small Top-Center Edge Hotspot**: Expands to **`100%` Full Stage** on any chord
   - **4 Outer Screen Corners**: Half-height (`1/2 H`) corner tiles matching the active chord's width
3. **Release the mouse button** while holding the chord to tile into place (or release the chord / press **`Esc`** first to drop freely).

### 3. Stage-Aware Workspace Presets (`Slots 1–9`)

Presets snapshot all visible standard windows across your active Stage and connected monitors—recording app bundle IDs, window title hints, front-to-back z-order, display UUIDs, and Stage-normalized coordinates.

- **Save / Update Slot `1–9`**: Press **`⌥⇧⌘1` … `⌥⇧⌘9`** (`Option + Shift + Command + 1..9`) or click **Save / Update** in the menu bar popover.
- **Apply / Restore Slot `1–9`**: Press **`⌥⇧1` … `⌥⇧9`** (`Option + Shift + 1..9`) or click **Apply** in the menu bar popover.
  - Launches missing apps automatically when **Launch Missing Apps on Restore** is enabled.
  - Unminimizes hidden/minimized target windows and restores z-order without breaking active Stage Manager groupings.
  - **Unplugged monitor fallback**: If a preset was saved with an external monitor that is currently unplugged, windows from that monitor proportionally map onto your MacBook's primary display.

---

## Configuration & Data Files

Settings and presets are stored as human-readable, atomically written JSON in:

- `~/Library/Application Support/WindowManager/config.json`
- `~/Library/Application Support/WindowManager/presets.json`

---

## Development & Troubleshooting Commands

| Command | Description |
| :--- | :--- |
| `make build` | Compile debug build via `swift build` |
| `make test` | Run all Swift Testing unit and integration suites (`swift test`) |
| `make icon` | Regenerate `Resources/AppIcon.icns` via `Scripts/GenerateAppIcon.swift` and `iconutil` |
| `make app` | Build release binary and package ad-hoc signed `build/WindowManager.app` |
| `make install` | Quit running instance and install `WindowManager.app` to `/Applications` or `~/Applications` |
| `make uninstall` | Quit running instance and remove installed `WindowManager.app` |
| `make run` | Build and launch `build/WindowManager.app` directly |
| `make reset-tcc` | Reset macOS Accessibility TCC entry (`tccutil reset Accessibility com.johannessarpola.windowmanager`) |
| `make clean` | Remove `build/` and run `swift package clean` |

> **Tip after reinstalling a new build**: Because local builds use ad-hoc code signing (`codesign --sign -`), macOS TCC ties Accessibility approval to the binary's code hash. If gestures stop responding right after running `make install` on an updated build, run **`make reset-tcc`**, reopen `WindowManager.app`, and re-approve Accessibility once.
