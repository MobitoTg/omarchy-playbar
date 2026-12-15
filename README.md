# Now Playing

Media controls for the [Omarchy](https://omarchy.org) bar. Previous, play/pause, next and the current track, for any MPRIS player.

![Now Playing on the Omarchy bar](assets/hero.png)

![Now Playing in use](assets/demo.gif)

Now Playing works with Spotify, browsers, web apps, mpv and anything else that publishes over MPRIS. It talks to MPRIS directly through Quickshell, so there's no helper script or extra package to install. When nothing is playing, it takes no room on the bar.

## Features

- **Controls on the bar.** Previous, play/pause and next sit next to the track title. The play/pause icon dims while paused.
- **A previous button that behaves like a car stereo.** More than three seconds into a track, it restarts the track. Near the start, it goes back one.
- **A title that scrolls.** Long titles scroll while the track plays and stop when it pauses.
- **One click to the player.** Left-click the title to bring the player's window to the front.
- **A card with the full picture.** Right-click for album art, title, artist, album and larger controls.
- **Sensible player choice.** With several players open, it follows the one that's playing. You can pin a different one from the card.
- **Web app pinning.** Follow one web app that runs in its own browser profile, even while your main browser plays something else.

## Requirements

- Omarchy 4.6 or later (built and tested on 4.6.1)
- A media player that supports MPRIS

## Install

```bash
omarchy plugin add https://github.com/MobitoTg/omarchy-nowplaying.git --enable
```

The widget lands beside the clock. Move it later by dragging it on the bar.

To install by hand instead:

```bash
git clone https://github.com/MobitoTg/omarchy-nowplaying ~/.config/omarchy/plugins/mbito.now-playing
omarchy bar put mbito.now-playing --section centerEnd
```

## Use

| Where | Input | What happens |
| --- | --- | --- |
| Previous | Click | Restarts the track if it's more than 3 seconds in and the player can seek. Otherwise, goes to the previous track. |
| Play/pause | Click | Plays or pauses. |
| Next | Click | Skips to the next track. |
| Title | Left-click | Brings the player's window to the front. |
| Title | Middle-click | Skips to the next track. |
| Title | Right-click | Opens or closes the card. |
| Widget | Scroll up / down | Previous / next. |
| Widget | Hover | Shows the title and artist in a tooltip. |


To bring a player forward, the widget asks the player to raise itself over MPRIS. If the player can't, it finds the player's window in Hyprland and focuses that instead.

On a vertical bar, the widget shows play/pause only.

### The card

![The Now Playing card](assets/popup.png)

The card shows album art, title, artist and album, with previous, play/pause and next. When more than one player is open, it also lists each one. Click a player to pin it. The pin lasts until the shell restarts.

### Which player it follows

Without a pin, the widget picks, in order:

1. The player that's playing
2. The last player that played
3. The first player with a track loaded

The `player` and `windowClass` settings narrow that list before it picks.

## Settings

All settings are optional. Add them to the widget's entry in `~/.config/omarchy/shell.json`.

| Setting | What it does | Default |
| --- | --- | --- |
| `player` | Follow only players whose MPRIS name, identity or desktop entry contains this text. Case-insensitive. Example: `"spotify"`. | Any player |
| `windowClass` | Follow only the browser instance that owns a window with this Hyprland class. Use it to pin a web app that runs in its own browser profile. | Unset |
| `maxWidth` | The widest the title gets before it scrolls, in pixels. | `180` |

To follow an Apple Music web app installed with `omarchy-webapp-install`:

```json
{ "id": "mbito.now-playing", "windowClass": "chrome-music.apple.com__-Default" }
```

To find a window's class:

```bash
hyprctl clients | grep class
```

## Privacy and safety

- **Plain text only.** Titles, artists and album names are drawn as plain text, so track metadata can't inject markup.
- **Window polling only when you ask for it.** The widget runs `hyprctl clients -j` every five seconds, but only when `windowClass` is set. It also runs it once when you click the title and the player can't raise itself.
- **One window command.** The only change it makes outside itself is focusing a window, using an address it has checked.
- **Album art comes from the player.** The card loads art from the address the player provides. Some players serve that from the web.
- **Nothing saved.** The widget writes no files. A pinned player is held in memory and cleared when the shell restarts.
- **Light on the bar.** The title only scrolls while a track is playing, the bar is visible and the card is closed. It stays still when reduced motion is on.

## Translations

The widget's text lives in `i18n/en.json`. To add a language, add a `<code>.json` file next to it with the same keys.

## Remove

```bash
omarchy plugin remove mbito.now-playing
```

## How this was built

Now Playing came out of one evening, when the media widget on my bar couldn't be clicked: the bar's drag-to-reorder was taking the clicks, and a service it depended on was missing. I run a team of AI agents on Claude Code, led by a chief-of-staff agent, and they diagnosed the fault and rebuilt the widget to talk to MPRIS directly. I set the behavior, including the previous button's three-second rule and the title click that brings the player forward. The agents wrote the code, turned it into a plugin anyone can install, checked it with Omarchy's plugin validator and rendered it headless to confirm the result. I'm mbito, a product manager who builds production software with AI agents. Read more at [mbitopm.com](https://mbitopm.com).

## License

[MIT](LICENSE)
