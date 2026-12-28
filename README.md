# OmaIsland

A Dynamic Island style pill for the Omarchy shell. It floats just below the
top edge, idles as a small capsule showing the clock, the playing track's
pulse and title, and the active status glyphs, and expands on hover or click.
When idle it tucks itself up into the edge (3px sliver) so it stays out of the
way; it slides back down for takeovers, an empty desktop, a fresh screenshot,
media and a hovering cursor. With multiple displays, it defaults to the
primary screen — the monitor at the layout origin (0,0) — and can be moved to
the focused display or pinned to a monitor name using the `screen` setting or
the pill's Displays menu.

![OmaIsland expanded, showing the playing track, clock and status glyphs](preview.png)

![The controls card with the audio device pickers, bar-widget chips and the running-apps row](preview-controls.png)

> **A personal fork of OmaIsland.** This pill descends from **Island**, created
> by **Ezz El Dine Ayman ([@Fantomas175](https://github.com/Fantomas175))** —
> all credit for the original plugin and its design is theirs. The lineage this
> fork continues is **OmaIsland**, built by **Kushal Meghani
> ([@KushalMeghani1644](https://github.com/KushalMeghani1644))**, which turned
> the notch into the floating pill and added the battery/Wi-Fi/Bluetooth menus,
> tray apps, notifications, live lyrics and the native weather, world-clock and
> AI-usage menus. This copy is **Tri Nguyen's
> ([@Johnyyd](https://github.com/Johnyyd))** personal fork: it starts from
> OmaIsland 1.19.0 and develops the pill for one setup, adding the features in
> [What this fork adds](#what-this-fork-adds). For the originals see
> [Island](https://github.com/Fantomas175/omarchy-island-plugin) and
> [OmaIsland](https://github.com/KushalMeghani1644/OmaIsland). The live-lyrics
> page additionally borrows LRC parsing and candidate-scoring logic from the
> [crmne.lyrics](https://github.com/crmne/omarchy-lyrics) plugin (MIT, © Carmine
> Paolino). All of these projects are MIT-licensed; this fork stays MIT.

## Features

The list below covers what the Island already does upstream — the original
plugin's notch, plus everything OmaIsland brought on top of it. The changes made
in this fork are in the next section.

- The notch became a floating pill with battery, Wi-Fi and Bluetooth quick
  controls. The idle pill keeps its clock, media pulse/title and status glyphs,
  but no longer shows the battery, Wi-Fi or Bluetooth icons; hovering opens the
  card, whose top-right shortcuts lead to the hidden per-service menus. While a
  track plays, a compact clock and date sit under those shortcuts so the card
  still shows the time; the seek bar uses the player's full track length.
- Clicking the battery, Wi-Fi or Bluetooth icon opens its own menu inside the
  Island, built from Omarchy's own live services: battery percentage, health,
  24-hour history and power profiles; nearby/saved Wi-Fi networks with a radio
  switch; paired and discovered Bluetooth devices with a radio switch and
  on-demand scanning. Wi-Fi and Bluetooth rows scroll with the wheel when the
  list overflows and can still be dragged to scroll,
  and right-clicking a row (or its trailing dots) opens connect/disconnect,
  forget, trust and settings actions. These menus are not part of the page
  carousel.
- Notification takeovers resolve a safe themed app icon, show up to two
  sender actions, open the default action from the notification text, and
  dismiss only that notification instead of clearing the whole queue.
- Auto-hide: the pill tucks into the top edge when idle and comes back for
  takeovers, the empty desktop, screenshots, media and hover. When the lyrics
  overlay is enabled but the track has no synced lyrics, or playback has not
  reached the first synced line yet, the compact playing pill stays visible
  instead of tucking away. A focused full-screen window (movie, presentation,
  game) tucks it too, over any takeover or running timer; moving onto the top
  sliver brings it back.
- Plugging in the charger plays a green arrival: the battery fills, a bolt pops
  in and a light sweeps across it, with the current percentage and time to full.
  Unplugging gets a quieter "On battery" flash.
- Live lyrics: a fourth card synced to supported tracks and on by default,
  looked up on LRCLIB. The overlay uses synced lyrics; instrumental tracks and
  tracks without synced lyrics leave the compact playing pill visible until
  the first synced line starts.
- System tray apps get a row of icons on the controls card: left-click runs
  the app's primary action, middle-click its secondary action, and right-click
  opens the app's own menu inside the Island.
- The controls card also mirrors the bar's widgets. Third-party plugins that
  live on the bar get a chip that opens the same panel or popup the bar widget
  opens, so replacing the bar does not strand them; the stock weather,
  world-clock and Shure MV7+ widgets get one too. Weather, the world clock and
  AI usage are also drawn natively inside the Island, so their chips and footer
  buttons open in-island menus instead of another window.
- A full launcher in the pill: the upstream Island uses Super+Space to open a
  search field for applications, Omarchy commands, files and folders, and the
  web. This fork uses Super+Alt+Space so Super+Space remains Omarchy's menu.
  Results are keyboard-navigable (arrows, Tab, Enter, Escape) and launch apps,
  open paths in the default app, or open addresses and searches in the default
  browser.
- Wheel navigation moves between the cards and between the menus: wheel up (or
  right) goes to the one on the right, wheel down (or left) back to the one on
  the left, wrapping around. When the pointer is over a menu or tray list that
  overflows, the vertical wheel scrolls that list instead and stops at its
  ends; a list that fits lets the wheel move between menus. Hovering a slider
  (output, microphone, display, pill opacity) and scrolling adjusts that slider
  instead. A sideways wheel or two-finger swipe moves between cards and menus
  too.
- The pill no longer tucks away while you are using it: panels opened from
  the controls card hold it down, the hover zone extends past the bottom
  edge of the card, and losing the hover gets a 700ms grace before the tuck
  (page switches shrink the card under a parked cursor; the old 250ms folded
  it before the cursor could follow). While the card is open it also checks
  the real pointer position, so a layer-shell hover that goes stale after a
  click or a menu still folds on hover-out.

## What this fork adds

Everything here is on top of OmaIsland 1.19.0. The sections further down
describe each one in full.

- **Notification history** under the bell chip in the clock card's footer:
  this session's notifications merged with the notification service's archive,
  unread badge, keyboard navigation, a × per row to delete just that
  notification, and clicking a row opens its source.
- **Clipboard history** inside the Island: searchable list of everything
  copied, image thumbnails, pin and delete by content, copies through the
  clipboard plugin's own helpers.
- **Focus mode**: a custom 1–1440-minute timer can silence notifications for
  the run (auto-DND, restored afterwards), roll into a 5-minute Pomodoro break,
  and survive a shell restart; the countdown rides on the compact pill. The
  same menu schedules a shutdown for any whole-minute duration from 1 to 1440
  through a transient systemd user timer, which can be canceled or rescheduled.
- **Screenshot takeovers**: a new screenshot takes over the pill with its
  thumbnail and file name; tap it to open the image.
- **Fullscreen overlay effects**: snow, sakura, leaves and other particles
  drift over every attached display, including fullscreen apps, without
  intercepting clicks or keyboard input. Presets use detailed SVG artwork
  bundled with the plugin, or you can let it change by month, or add up to 12
  emoji/text items or local image files (validated, or picked with the file
  chooser) from the Screen overlay menu inside the Island; Count, Speed, Size
  and Opacity tune the look, and Reset restores the snow defaults. With
  **Catch on edges** enabled (the default), most particles (about 75%) fall
  straight through the top edges of visible windows — tiled, floating and
  pinned alike — while the rest land briefly, fade out and fall again; whatever
  reaches the bottom edge of the screen rests there before fading. Turn it off
  to let every particle pass straight through.
- **Peek Desktop**: one chip sweeps every non-pinned window of the active
  workspace onto a scratch workspace so the desktop shows through, and puts
  them back afterwards.
- **Repeat track**: the now-playing controls gain a repeat button. Players with
  MPRIS loop support loop the current track natively; for those without it the
  island restarts the track at the end, so browser videos repeat too.
- **Picture-in-picture**: the now-playing card's PiP button mirrors the
  player's window live into a small always-on-top box in the corner, so a
  playing video stays visible while you work elsewhere. Click the box to
  play/pause, the expand button focuses the real window, and the close button
  dismisses it (or `media pip` over IPC). Run `pip` over IPC to put the focused
  application window into PiP. The box starts with the whole
  player window; hover the box and pick Move or Frame with its corner
  buttons: in Move mode dragging repositions the box, in Frame mode
  dragging selects the exact region to show — for a browser window, just
  the video area (right-drag or Alt-drag frames in either mode) — and the
  fullscreen button returns to the whole window. Drag the top-left corner
  (or scroll on the box) to resize it, and double-click the corner to
  reset size and position. The overlay is session-only.
- **Live lyrics on the pill**: the Overlay chip keeps just the current and next
  line on the pill itself, wrapping long lines and growing the pill to fit
  them; it keeps advancing while the island is idle, and the choice persists.
  The −/+ chips beside it nudge the sync by 0.1s steps (click the readout to
  reset); the offset is remembered per track and applies to the card and the
  overlay alike.
- **Running apps row and per-window actions**: every open window gets a chip,
  with windows listed per app — focus, minimize, float, pin, move to another
  workspace, close — all keyboard-navigable.
- **Launcher on `SUPER + ALT + SPACE`** (leaving `SUPER + SPACE` for Omarchy's
  own menu) that also searches open windows, most recently focused first.
- **Wireless accessory batteries** in the battery menu: the charge left in a
  headset, mouse or keyboard, read reactively from UPower.
- **PipeWire device pickers** under the Output and Microphone sliders.
- **Ethernet alongside Wi-Fi** in the network menu: wired interfaces — the
  built-in port and a phone sharing its connection over USB — are listed above
  the Wi-Fi networks as Connected, Not connected or No cable, the header shows
  `Ethernet · <interface> · <Wi-Fi state>`, and the card's network chip switches
  to the Ethernet glyph while a wired connection is up. It comes straight from
  NetworkManager's device list, so nothing polls. The interface carrying the
  default route is starred with its address and gateway (`★ enp0s20u4 —
  10.38.151.1 · via 10.38.151.25`), read from one bounded snapshot when the
  menu opens. The **Prefer wired** chip in the Ethernet header (or
  `preferwired` over IPC) pins the wired profile's route metric below Wi-Fi's
  so a tether carries the default route while plugged in, and clears the
  metrics again when switched off; the choice persists. A Tailscale row under
  the network list shows its state, IPv4 address and exit-node use when the
  CLI is installed, and clicking it brings the tunnel down or up.
- **Storage in the system card**: every filesystem `lsblk` reports — internal
  SSDs, mounted partitions and plugged-in USB drives, mounted or not — with
  used/total, a usage bar and the disk model; swap, loop images and LUKS
  containers are folded into their filesystems. Clicking a mounted volume
  opens it in the file manager.
- **A sprite at the pill's right edge** (the bundled Zero Two GIF): it
  animates the whole time the pill shows it, music playing or not, instead
  of resting on its first frame while idle, and it sits inset from the
  capsule's top and bottom edge (`spriteGap`) so a small gap of the pill's
  height stays empty above and below it. It keeps animating at the right
  edge of the lyrics overlay pill too, with the lines giving it room.
  Bring your own character with `spriteSheet` — see
  [Custom sprite sheet](#custom-sprite-sheet) — or turn it off with
  `"sprite": false`.
- **Album-art backdrop**: the playing record's artwork, blurred and dimmed,
  fills the capsule behind the cards, so the pill carries the record's
  colours instead of flat black — on the compact pill, the now-playing
  card and the lyrics card alike, crossfading when the track changes. The
  dense controls and system pages, the launcher and the service menus
  keep the flat surface so their rows stay readable. Toggle it with
  `artbg` over IPC or `"artBackground": false` in the settings.
- **Multi-display controls**: with two or more displays attached the pill
  lives on one screen — the monitor at the layout origin by default — and a
  **Displays** menu (monitor chip in the clock card's footer) lists every
  attached display with its resolution, scale and position, focuses one on
  click, and switches the pill between Primary, Focused or a pinned monitor
  name. The choice persists in `screen`. The picture-in-picture box follows
  the display its player is on, not the pill's.
- **Performance and feel**: idle hot paths trimmed, icon caching, cheaper glow,
  no cursor polling while idle, and smoother hover-in/retract.

## Hidden menus

Hover the Island. Battery, Wi-Fi and Bluetooth shortcuts sit in the top-right
corner; Weather, World clock and AI usage sit in the first-card footer. Each
icon opens its own section, with one entry point per menu. Battery shows details,
power profiles and the charge left in wireless accessories; Wi-Fi lists wired
Ethernet interfaces above nearby networks — the default-route interface is
starred with its IP and gateway, a Prefer wired chip pins the wired route, and
a Tailscale row shows the tunnel state when the CLI is installed; Bluetooth lists
devices;
Weather shows current conditions and forecast; World clock lists local and
configured zones; AI usage lists provider records; Displays (only with two or
more displays attached) lists each monitor with its resolution, scale and
position, focuses one on click, and sets which screen the pill lives on —
Primary, Focused or a pinned monitor name. The controls card keeps only
the output, microphone and display sliders, so those controls are not repeated
there. The wheel moves between menus (battery → Wi-Fi → Bluetooth → weather →
clocks → agents → notifications → clipboard → timer → screen overlay →
displays), wheel up going
to the menu on the right and wheel down back to the left; a sideways wheel or
two-finger swipe does the same. While the pointer is over a menu or tray list that
overflows, the wheel scrolls the list instead and stops at its ends; hovering a
slider (output, microphone, display or pill opacity) and scrolling turns it up
or down. Right-click a Wi-Fi or Bluetooth row, or click its trailing dots, for more:
connect or disconnect, forget a saved
network or paired device, trust or untrust a Bluetooth device, and, when the
stock panel's widget is on the bar, jump to that panel. Clicking a new secured
Wi-Fi network asks for its passphrase in the card itself (with a username for
enterprise networks) and connects in place, so adding a network does not depend
on the bar's panel. The form replaces the list inside the same card, keeping the
Island's shape. A menu never times out while the pointer is on it; move the
pointer off the card to fold it, or press Escape, the close button, or the same
shortcut. The stock power, network and Bluetooth bar widgets are not needed for
these controls. Notification history remains owned by Omarchy's notification
service.

## Weather, world clock and AI usage

The first card's footer is the only place with weather, world-clock and
AI-usage shortcuts. Clicking any of them opens that menu inside the Island;
weather temperature is shown when enabled, and the AI glyph turns urgent when
any agent is at 90% of a limit. The three menus share the
battery/Wi‑Fi/Bluetooth header styling; world-clock and AI-usage lists scroll
with the wheel or by dragging when they outgrow the card.

- **Weather** reads `https://wttr.in/<place>?format=j1` through the bounded fetcher:
  current conditions, location, feels-like/humidity/wind/rain, today and the
  next two days. A place pinned in Omarchy's
  `~/.local/state/omarchy/settings/weather.json` (coordinates or name) is used
  instead of IP lookup, with Omarchy's units and country. It is fetched when
  the menu opens and every 30 minutes while `weather` is on. With `weather`
  off, no request is made until you open the menu; the temperature stays out of
  the pill.
- **World clock** shows local time first, then every configured `clocks` zone
  with its time, day/night mark and distance from home. With no `clocks`
  configured, it follows the Elsewhen widget already on the bar, so the menu is
  useful without duplicating the same cities in two places.
- **AI usage** reads the records Omarchy's own agents collector writes to
  `${XDG_STATE_HOME:-~/.local/state}/omarchy/agents/usage/`. Each provider shows today's tokens,
  its worst rate-limit meter and reset, or its prepaid balance/spend. It never
  starts a collector of its own.

Moving from one of these menus (or battery/Wi‑Fi/Bluetooth) to another uses the
same 350ms hand-off as the rest of the Island: the card folds back to the
compact pill, then opens the new menu.

The IPC routes are `menu weather`, `menu clocks` and `menu agents`, so they can
be bound like the other menus:

```lua
o.bind("SUPER + SHIFT + W", "Weather", "omarchy-shell io.github.tringuyen.island menu weather")
o.bind("SUPER + SHIFT + T", "World clock", "omarchy-shell io.github.tringuyen.island menu clocks")
o.bind("SUPER + SHIFT + A", "AI usage", "omarchy-shell io.github.tringuyen.island menu agents")
```

The seasonal overlay can be toggled with `omarchy-shell
io.github.tringuyen.island overlay`; choose a manual preset with
`omarchy-shell io.github.tringuyen.island overlaypreset snow` (also `sakura`,
`halloween`, `leaves`, `hearts` or `stars`), and turn landing on window tops
and the screen bottom on or off with `overlaycatch on` or `overlaycatch off`.

## Running apps and the system tray

The controls card's Apps row shows every open window, grouped by app, alongside
any tray-only StatusNotifierItems the bar's tray widget reads. Left-click a
running app to focus its most recent window, or a tray-only app to run its
primary action. Right-click a running app for a list of its windows: click a
row to focus it, its trailing close button to end that window, or the chevron
at the row's right for what else can be done with it — minimize or restore,
toggle floating or pinned (their current state is checked; the state is read
fresh from Hyprland when the actions open), move it to another workspace from
a sideways row of number chips (the current workspace filled in), or close it. Pinning a tiled window floats it first, as Hyprland
requires a floating window to pin. These menus are keyboard-navigable while
they hold focus: ↑/↓ select a row, → opens its submenu (or moves along the
workspace chips), ← goes back a level (or to the previous chip), and Enter
confirms. When the app also publishes a tray menu,
the list ends with "App menu". Middle-click closes
the app's most recent window, or runs a tray item's secondary action. Apps that
publish no D-Bus menu, such as Windows apps under Wine, draw their own context
menu at the pointer instead. Hovering an icon names the app, and a
single-window app also shows that window's title. More than a dozen apps
collapse into a "+N" chip; the bar's tray drawer remains the place to pin or
hide tray items.

The launcher searches open windows too: type any part of a window title, or
prefix the query with `w ` to see nothing but windows, most recently focused
first. Both paths bring a window back from the minimized workspace before
focusing it.

![A tray app's own menu opened inside the Island](preview-tray.png)

## Other bar widgets

The controls card mirrors the rest of the bar. Any widget on the bar that can
open a panel or popup — third-party plugins included — gets a chip beside the
stock panel chips, headed by a "Plugins" caption on the same row (like the
"Apps" caption of the running-apps row below it), with the plugin's own
display name in the tooltip. Under the Output slider, the available PipeWire
output devices are listed with the current default checked and its volume;
clicking one switches the default output — speakers, headphones, Bluetooth —
without opening the audio panel. The Microphone slider carries the matching
input-device picker. The lone power chip in the row above carries a
"Battery" label with the current charge percentage. The
Island reads the running shell's effective bar layout, so adding, moving or
removing a widget on the bar adds, moves or removes its chip.

Widgets that only display state and react to a click — the update badge,
keyboard layout and night-light schedule — have no panel to open, so they get
no chip: there is no generic way to replay a bar widget's click from outside
the bar. The Island's own status row already covers the night-light state. The
chips open widgets through the shell first and fall back to the widget's own IPC
(`show`, then `open`, then `toggle`), so popup-based widgets that do not expose
the shell's open/close/opened contract still work.

### Keyboard shortcuts

These Island shortcuts are currently configured in
`~/.config/hypr/bindings.lua`:

```lua
o.rebind("SUPER + ALT + SPACE", "Island launcher", "omarchy-shell io.github.tringuyen.island launcher")
o.rebind("SUPER + SHIFT + ALT + comma", "Notification history", "omarchy-shell io.github.tringuyen.island menu notifications")
o.bind("SUPER + CTRL + SHIFT + P", "Focused window PiP", "omarchy-shell io.github.tringuyen.island pip")
```

The PiP shortcut puts the focused window into PiP without opening its context
menu; the equivalent IPC command is `pip`. The launcher shortcut replaces the
dock's Apps panel while leaving `SUPER + SPACE` for Omarchy's own menu. It
widens the Island into a search field, and pressing it again (or Escape) closes
it. The IPC commands are `launcher` to toggle and `search <query>` to open with
text already filled in.

The notification shortcut opens the Island's history instead of replaying
recent notification cards through the stock service. For optional shortcuts to
other menus and live lyrics, add bindings such as these:

```lua
o.rebind("SUPER + CTRL + P", "Battery", "omarchy-shell io.github.tringuyen.island menu battery")
o.rebind("SUPER + CTRL + N", "Wi-Fi", "omarchy-shell io.github.tringuyen.island menu wifi")
o.rebind("SUPER + CTRL + B", "Bluetooth", "omarchy-shell io.github.tringuyen.island menu bluetooth")
o.bind("SUPER + CTRL + ALT + L", "Live lyrics", "omarchy-shell io.github.tringuyen.island lyrics")
```

The service-menu shortcuts open without moving the mouse. Switching between
them briefly returns to the compact pill before opening the new menu. The live
lyrics shortcut opens the lyrics card with the card transition. Live lyrics
are on by default; set `"lyrics": false` in the plugin settings to turn them
off. The lyrics card's Overlay chip (or `lyricsoverlay` over IPC) keeps just the
current and next synced lyric lines on the pill; long lines wrap and the pill
grows to fit them. If a track has no synced lyrics (including an instrumental
result), or the first synced line has not started yet, the compact pill remains
visible while playback continues. The lyric takeover begins when a synced line
becomes active. Tapping the lyric pill (or Escape while it is showing) turns
the overlay off. The choice persists across shell
restarts. The −/+ chips beside it shift the sync in 0.1s steps (the readout
shows the current offset and resets it when clicked), remembered per track,
for badly timed LRC files. Escape folds a service menu away, and
pressing its shortcut again toggles it closed.

The notification menu — the bell chip in the clock card's
footer, or `menu notifications` over IPC — lists what this session saw merged
with the service's own history file (24 hours), plus the notification
center's archive when that plugin is installed (30 days). Clicking a row
opens its source: the notification's `--exec` command when it carries one,
else the sending app's window, else its site, else the app itself. The list
is keyboard-navigable while it holds focus: ↑/↓ move through it (scrolling
the selection into view), Enter opens the selected notification, and Delete
removes it. Arrivals
since the history was last opened badge the bell chip with a red count; the
read marker persists in `~/.local/state/omarchy/oma-island-notifications.json`.

The system page's clipboard button opens the clipboard history inside the
Island instead of Omarchy's panel: the newest 200 entries from the clipboard
plugin's archive (`clipboard-history.json`), searchable from the field at the
top. Escape clears the search first, then closes; ↑/↓ and Enter work like in
the notification list, and copies go through the plugin's own paste helpers
(`omarchy-clipboard-paste-text` / `-file` with `--copy-only`), so images and
the plugin's bookkeeping behave exactly as in its own panel. Each row also
carries a pin toggle (pinned entries stay on top, through searches) and a
delete button; pins and deletions are remembered by entry content in
Island's state file, leaving the plugin's archive untouched. Hovering an
image row enlarges it next to the cursor, and the header's
**Clear >7 days** chip bulk-hides entries Island has known for over a
week (the archive carries no timestamps, so first-seen times are stamped
into the state file; pinned entries are always kept). The chip arms on
first click and clears on the second.

The focus timer section (footer chip, or `menu timer`) accepts any whole
duration from 1 to 1440 minutes and starts, pauses and resets from there;
Space toggles start/pause while it is open. While a timer is active the compact
pill stays up showing the remaining time and does not tuck away, and finishing
flashes a takeover.
Two chips under the duration toggle automatic notification silencing for focus
runs (restored afterwards, or immediately when switched off mid-run) and
Pomodoro mode, which rolls straight into a 5-minute break and stops there
for the next round. The chosen duration and timer's end time persist in
Island's state file, so a restart resumes the countdown instead of losing it.
Under the action row, enter any whole number of minutes from 1 to 1440 to arm
a shutdown: a transient systemd user timer (`oma-island-shutdown`) runs
`omarchy-system shutdown` when it fires. The action shows the remaining time;
tap it again to cancel, or enter a different duration to reschedule. The
deadline persists in Island's state file too, so a shell restart keeps the
countdown; the shutdown itself stays with the systemd user manager. New screenshots take over the pill with their
thumbnail and file name instead of a plain peek; tapping it opens the image.

Peek Desktop (the monitor chip on the system page, or `peekdesktop` over IPC)
sweeps every window of the active workspace onto a scratch special workspace
— pinned windows stay — so the desktop shows through; pressing it again puts
every window back on the workspace it came from. Bind it to any free key.

## Launcher

Super+Alt+Space turns the Island into a launcher. It searches these sources
together:

- **Apps** from the same desktop entries the Omarchy launcher and dock use,
  ranked by name prefix, acronym and keywords. Enter launches the highlighted
  app through `uwsm-app`; terminal apps use `omarchy-launch-tui`.
- **Open windows** from Hyprland's client list, one result per window, ranked by
  title match and then by how recently the window was focused. Enter focuses
  the window, moving it back from the minimized workspace first. Prefix the
  query with `w ` to search nothing but windows.
- **Omarchy commands** from `omarchy commands --json`, so the command list
  follows the installed Omarchy version instead of a hard-coded list. Search a
  command name or its description and press Enter to run that Omarchy route.
  Commands with required arguments are omitted because the launcher does not
  prompt for them. Install routes open in the default terminal so interactive
  prompts and sudo can work.
- **Omarchy menus** from Omarchy's own `omarchy-menu.jsonc` tree, including
  nested Install, Remove, Setup, Appearance, Trigger, Update, Learn and System
  entries. Search a menu or option by its full path, label, alias or
  description. Menus open and navigate inside Island; submenu providers,
  translations, hardware and region conditions, checked state and disabled
  state come from Omarchy's own menu model. Actions use the action attached to
  the selected Omarchy menu item.
- **Files and folders** under your home directory, matched case-insensitively
  by name; hidden files and folders are skipped by default. Search uses `fd`
  when available and falls back to `find`, excludes caches, build directories
  and VCS metadata, and stops after two seconds. Enter opens the highlighted
  path with `xdg-open`, which uses your configured default file manager for
  folders. Type a path such as `~/Downloads/report` to search within that
  directory; typing an existing path also offers it directly to open.
- **The web.** A bare word or phrase offers a DuckDuckGo search; something that
  looks like a host (`example.com`, `localhost:3000`, `https://…`) offers the
  address itself. Both open in the default browser through
  `omarchy launch browser`.

Type to filter; `↑`/`↓`, `PageUp`/`PageDown` and `Tab`/`Shift+Tab` move the
selection, `Enter` opens it, and `Esc` closes the launcher. The footer shows the
result count and whether the file search is still running. Apps are listed
alphabetically when the field is empty. Clicking a row opens it; hovering a row
selects it.

## Install

OmaIsland needs Omarchy Quattro (the Quickshell shell). It installs as a
service plugin:

```sh
omarchy plugin add https://github.com/Johnyyd/OmaIsland --enable
```

The plugin ID is `io.github.tringuyen.island`. `keepLoaded` is set, so
the plugin survives rescans; run `omarchy restart shell` once after updating to
load new code.

### Enable mpv controls (optional)

The Island finds mpv windows on its own, but mpv does not let other programs
control playback by default. To enable the Island's Previous/Next, play/pause,
repeat and seek buttons, mpv must create a local IPC socket when it starts.
This is a Unix socket on your computer, not a network port.

1. Find the mpv config directory and create it if needed:

   ```sh
   mpv_dir="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"
   mkdir -p "$mpv_dir"
   printf 'Socket path: %s/oma-island.sock\n' "$mpv_dir"
   ```

2. Open the config file in a text editor (this command uses `nano`; it creates
   the file if needed):

   ```sh
   nano "${XDG_CONFIG_HOME:-$HOME/.config}/mpv/mpv.conf"
   ```

   Add one line using the full socket path printed above, prefixed with
   `input-ipc-server=`. For example, if the printed path is
   `/home/alex/.config/mpv/oma-island.sock`, add:

   ```ini
   input-ipc-server=/home/alex/.config/mpv/oma-island.sock
   ```

   Do not type `$XDG_CONFIG_HOME` literally in `mpv.conf`; replace it with the
   actual path printed by the command. If the file already has an
   `input-ipc-server` setting, edit that line instead of adding a second one.
   In nano, save with `Ctrl+O`, press `Enter`, then exit with `Ctrl+X`.

3. Save the file, then close and reopen mpv. mpv reads `mpv.conf` only when it
   starts, so restarting the Island or rebooting before adding this setting
   will not enable IPC.

To check that IPC is available, run this while mpv is open:

```sh
test -S "${XDG_CONFIG_HOME:-$HOME/.config}/mpv/oma-island.sock" \
  && echo "mpv IPC socket found" \
  || echo "mpv IPC socket missing"
```

If the socket is still missing, confirm the line in `mpv.conf` matches the
printed path and make sure mpv is not launched with `--no-config`. The Island
retries the connection while an mpv window is open; no background script is
needed.

### Upgrading from Island or an early OmaIsland build

Early OmaIsland builds reused the original's ID, `maestro.island`. This fork
uses its own ID, so remove the old copy before installing:

```sh
omarchy plugin disable maestro.island
omarchy plugin remove maestro.island
```

Then install OmaIsland as above. If you kept settings under the old
`maestro.island` block in `~/.config/omarchy/shell.json`, copy them into the
new `io.github.tringuyen.island` block.

### Alongside the original Island

The original Island is a separate plugin that also uses `maestro.island`.
OmaIsland can be installed alongside it, but enable only one at a time or you
will see two pills.

## Remove

```sh
omarchy plugin disable io.github.tringuyen.island   # turn it off, keep the files
omarchy plugin remove io.github.tringuyen.island    # disable and delete the plugin folder
```

The shell's own toasts and notifications return as soon as the island is
disabled. Disabling also makes the shell drop the plugin's entry from
`shell.json`; the plugin keeps the last settings it saw in
`~/.local/state/omarchy/oma-island-settings.json` and writes them back when it
is enabled again, so lyrics, weather, clocks and opacity survive the round
trip. That cache holds nothing but those settings. `omarchy plugin remove`
deletes the plugin folder and leaves the cache behind; delete
`~/.local/state/omarchy/oma-island-settings.json` by hand if you want the
settings gone.

## Settings

The plugin reads its own entry in `~/.config/omarchy/shell.json` and follows edits to it without a restart. Disabling and re-enabling the plugin keeps these values, even though the shell removes the entry on disable.

```json
{
  "id": "io.github.tringuyen.island",
  "opacity": 0.7,
  "weather": false,
  "lyrics": true,
  "clocks": [
    { "label": "NYC", "tz": "America/New_York" },
    { "label": "CAI", "tz": "Africa/Cairo" }
  ]
}
```

| Key | Default | Meaning |
|-----|---------|---------|
| `opacity` | `0.7` | Pill background opacity, 0.3 to 1. Also adjustable by scrolling or dragging the Opacity slider on the pill's second card (hover the pill and swipe or click the page dots); the slider saves here. |
| `autoHide` | `true` | Tuck the pill up into the top edge when idle, leaving a 3px sliver, so it does not cover app content. It comes back on its own for a hover on the sliver, any takeover, an empty desktop (the home page has no windows to cover), a new screenshot in `~/Pictures/Screenshots` (or `OMARCHY_SCREENSHOT_DIR`), media starting and track changes. When the lyrics overlay is on but the track has no synced lyrics, or the first synced line has not started, the compact playing pill stays visible instead of tucking. It stays down while you are using it: a panel opened from the controls card holds it open, and a lost hover gets a 700ms grace before the tuck. Set to `false` to keep the pill always visible. |
| `tuckFullscreen` | `true` | Tuck the pill away while the focused window is full-screen (movie, presentation, game), even if a takeover or focus timer is active, so content is never covered. Hovering the top sliver or opening a menu brings it back as usual; exiting fullscreen briefly reveals it before normal `autoHide` rules resume. Set to `false` to leave full-screen windows under the normal `autoHide` rules. |
| `screen` | `primary` | Which display the pill lives on when several are attached: `primary` for the monitor at the layout origin (0,0), `focused` to follow the monitor with focus, or a monitor name such as `DP-4` to pin it. Anything else — an unknown name, a typo — falls back to `primary`, and with a single display every choice is that display. Change it from the Displays menu (monitor chip in the clock card's footer, present only with two or more displays); the menu also focuses a display on click. |
| `overlay` | `false` | Show falling particles on every attached display. The fullscreen overlay is click-through, takes no keyboard focus and stays visible over fullscreen apps. Toggle it in the Island's Screen overlay menu or with `overlay` over IPC. |
| `overlayAuto` | `false` | Choose the seasonal preset by month: snow in December/January, hearts in February, sakura in March/April, stars in May–August, leaves in September/November and Halloween in October. Selecting a preset, editing items, moving any slider (including Opacity), or Reset switches to manual mode. |
| `overlayPreset` | `snow` | Active particle preset (`snow`, `sakura`, `halloween`, `leaves`, `hearts`, `stars` or `custom`). Presets are also selectable with `overlaypreset <id>` over IPC. |
| `overlayItems` | preset-specific (bundled SVG artwork) | Up to 12 particle entries: text/emoji up to 8 characters, or local image paths (PNG, GIF, WebP, SVG, JPG/JPEG) up to 260 characters. Paths may be `~/...`, absolute or relative to this plugin; presets point at `assets/overlay/*.svg`. The Screen overlay menu checks that an image file exists before adding it and can pick one with the desktop file chooser. |
| `overlayCount` | preset-specific (`40` for snow) | Number of particles, clamped to 0–200. |
| `overlaySpeed` | preset-specific (`1` for snow) | Falling speed multiplier, clamped to 0.2–3. |
| `overlaySize` | preset-specific (`22` for snow) | Shared glyph and image size in pixels; image height uses this size and width follows its aspect ratio. Clamped to 6–96. |
| `overlayCustomItems`, `overlayCustomCount`, `overlayCustomSpeed`, `overlayCustomSize` | saved when entering a preset from Custom | Preserve the custom particle list and slider values while another preset or Auto mode is active; selecting Custom restores them. The first visit to Custom seeds from the currently active look instead of starting blank. |
| `overlayOpacity` | `0.8` | Particle opacity, clamped to 0.1–1. Also adjustable with the Opacity slider in the Screen overlay menu. |
| `overlayCatch` | `true` | About a quarter of particles land on the top edges of visible windows (tiled, floating and pinned) while the rest pass through; particles reaching the bottom edge of each screen always rest for a few seconds, fade out and respawn from the top. Set to `false` to let every particle pass through to the normal bottom wrap. Also toggled by the Catch on edges chip in the Screen overlay menu or `overlaycatch on\|off` over IPC. |
| `lyrics` | `true` | Live lyrics on a fourth card, highlighted in time with the track; tap a line to seek. On unless set to `false`. Looks up supported MPRIS players on `https://lrclib.net` using track metadata; the local mpv IPC player is not looked up. The pill overlay requires synced lyrics. |
| `sprite` | `true` | The 8-bit sprite at the right edge of the compact pill: it dances whether or not music is playing, for as long as the pill shows it. Set to `false` to hide it (and shrink the pill back). |
| `spriteSheet` | bundled Zero Two GIF | Custom sprite sheet image; see [Custom sprite sheet](#custom-sprite-sheet). A path that fails to load falls back to the bundled GIF. |
| `spriteFrames` | `5` | Number of frames in a PNG sheet (frame 1 idle, 2–N the animation loop), clamped to 1–32. Ignored for GIFs, whose frame count and timing come from the file. |
| `spriteGap` | `4` | Vertical gap, in pixels, the sprite leaves between itself and the pill's top and bottom edge (0–10). The sheet is drawn `32 − 2 × spriteGap` tall and its width follows, so the capsule shows a small empty band above and below it. `0` puts the sprite back edge to edge. |
| `artBackground` | `true` | Album-art backdrop: while media plays, the track's artwork fills the capsule blurred and dimmed under the cards, on the compact pill, the now-playing card and the lyrics card. Set to `false` for the flat surface everywhere. Also toggled by `artbg` over IPC. |
| `weather` | `false` | Show the current temperature in the pill. The Weather menu is always available and fetches `https://wttr.in/<place>?format=j1` on open; `<place>` is empty for IP lookup. With this on it also refreshes every 30 minutes. Your IP is visible to that service. |
| `clocks` | `[]` | Up to 3 world clocks. `tz` is an IANA timezone name. With none configured, the World clock menu follows the Elsewhen widget on the bar. |

### Custom sprite sheet

Two formats are supported, both drawn at the pill's right edge, inset
`spriteGap` pixels from its top and bottom edge:

- **GIF** (the bundled Zero Two GIF is one, with its corners rounded in the
  asset). It animates on its own the whole time the pill shows it, music
  playing or not; its frame count and timing come from the file, so
  `spriteFrames` does not apply. Keep it small — the bundled one is
  171×96, 60 frames, about 185KB.
- **PNG strip** — one horizontal strip of equal frames on a transparent
  background, drawn with smoothing off, so paint at 16×16 (or 32×32) per
  frame and keep the whole sheet small. Frame numbering is the contract:

  - **Frame 1 — idle.** Shown, completely still, whenever nothing is playing.
  - **Frames 2–N — animation.** Looped in order while music plays.

  A one-frame sheet is therefore a static mascot; a two-frame sheet jumps
  between its resting pose and one alternate pose.

Point the settings at your file, ideally outside the plugin folder so
updates don't overwrite it:

```json
{
  "spriteSheet": "~/.config/omarchy/sprites/my-sprite.gif"
}
```

Paths may be `~/...`, absolute, or relative to the plugin folder. For PNG
strips the dance steps every 170ms and is intentionally not configurable.
The sprite also keeps animating at the right edge of the lyrics overlay
pill, whose text column narrows to leave it room.

## Dependencies

OmaIsland relies on the tools that ship with Omarchy: `omarchy` /
`omarchy-shell`, `wpctl` (PipeWire), `pactl`, `fuser`, `powerprofilesctl`, `jq`, and
the `omarchy-network-wifi`, `omarchy-bluetooth`, `omarchy-brightness-display`,
`omarchy-capture-screenrecording`, `omarchy-reminder` and `omarchy-toggle`
helpers, plus `nmcli` and `ip` for the network snapshot and `lsblk` for the
storage list; the Tailscale row
needs the `tailscale` CLI and stays hidden without it. It uses Quickshell's Qt 6 QML modules for media, networking, Bluetooth,
UPower, PipeWire and the system tray. The launcher uses `fd` for fast file
name search when it is installed (it ships with Omarchy) and falls back to
POSIX `find`; `xdg-open` and `gtk-launch` come with the desktop. No extra
packages, binaries or services are installed.

## Privacy and network

Live lyrics are on by default. For supported MPRIS players, the track title
and artist are sent to `https://lrclib.net` for lookup; if the exact match
misses, the plugin makes search requests. The local mpv IPC player is not
looked up. Set `"lyrics": false` to keep track metadata local. The album-art
backdrop loads the artwork URL the player publishes — for most streaming
players a remote image — once whenever a track's artwork changes; set
`"artBackground": false` to keep the pill off the network for it. Weather hits
`https://wttr.in` when its menu is opened, and every 30 minutes only while
`weather` is `true`; its temperature stays out of the pill otherwise. AI usage
reads local records from
`${XDG_STATE_HOME:-~/.local/state}/omarchy/agents/usage/` and never contacts a
provider itself. The status script runs local commands only (`pactl`, `fuser`,
`omarchy ...`) to read mic, camera, recording, reminder and toggle state. Battery history is read from Omarchy's local
`~/.local/state/omarchy/battery/usage.json` file. Launcher file search runs
locally and reads only path names; a web search or typed address opens in your
default browser, so the query or address goes to DuckDuckGo (or the site you
typed). Omarchy command suggestions come from the local
`omarchy commands --json` output. Nothing is sent while the launcher is closed.

## Validation

```sh
omarchy plugin validate .
/usr/lib/qt6/bin/qmllint -I /usr/share/omarchy/shell \
  Main.qml BatteryModel.js ClipboardModel.js IslandMenus.js LauncherModel.js \
  Lyrics.js NetworkModel.js NotificationModel.js ScreenModel.js Settings.js SystemModel.js
node --test tests/
```

`tests/` runs the pure JavaScript helpers the QML leans on, including lyrics,
network and launcher parsing, timer duration bounds, settings restoration
across a disable/re-enable, and [ScreenModel.js](ScreenModel.js) picking the
pill's screen.

## Credits

- **[Island](https://github.com/Fantomas175/omarchy-island-plugin)** — the
  original Dynamic Island notch for the Omarchy shell, by **Ezz El Dine Ayman
  ([@Fantomas175](https://github.com/Fantomas175))**: the notch, its media
  controls, takeovers and status toggles all come from there.
- **[OmaIsland](https://github.com/KushalMeghani1644/OmaIsland)** — the
  maintained fork this project is based on, by **Kushal Meghani
  ([@KushalMeghani1644](https://github.com/KushalMeghani1644))**: the notch
  became the floating pill and its cards, and the battery/Wi-Fi/Bluetooth menus,
  tray apps, notification takeovers, live lyrics card, launcher and the native
  weather, world-clock and AI-usage menus are their work. This fork starts from
  its 1.19.0 release.
- **[crmne.lyrics](https://github.com/crmne/omarchy-lyrics)** — LRC parsing and
  the candidate-scoring approach behind the lyrics lookup, by **Carmine Paolino**
  (MIT). Adopted in `Lyrics.js`.

**This fork** is maintained by **Tri Nguyen
([@Johnyyd](https://github.com/Johnyyd))** for personal use. It is not the
upstream project: improvements that belong in OmaIsland should go to
[its repo](https://github.com/KushalMeghani1644/OmaIsland), and fixes to the
original design to [Island's](https://github.com/Fantomas175/omarchy-island-plugin).

## License

MIT — © 2026 Ezz El Dine Ayman (original Island), © 2026 Kushal Meghani
(OmaIsland), © 2026 Tri Nguyen (this fork's changes), plus © 2026 Carmine
Paolino for the LRC parsing and candidate scoring adapted in `Lyrics.js`. See
[LICENSE](LICENSE).
