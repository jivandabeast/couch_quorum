# Couch Quorum

A lightweight, controller-first Linux launcher for the Jackbox games you have
installed through Steam. Unofficial; not affiliated with Jackbox Games.

No Jackbox files are included. Pictures and descriptions are read from the packs
you have installed.

## Install (Steam Deck and other Linux)

1. On a Deck, switch to Desktop Mode. Open a terminal (Konsole) and run:

       mkdir -p ~/Applications && curl -L https://github.com/jivandabeast/couch_quorum/releases/latest/download/couch-quorum-linux-x86_64.tar.gz | tar xz -C ~/Applications

   You can also download the file from the
   [releases page](https://github.com/jivandabeast/couch_quorum/releases) and extract it.
2. In Steam: Games > Add a Non-Steam Game > Browse, and pick
   `Applications/couch-quorum/couch-quorum.x86_64`.
3. On a Deck, return to Game Mode. It is in the library under Non-Steam.

### Updates

At startup the app asks GitHub whether there is a newer release. If there is, an
Update button appears; nothing is downloaded until you press it. The download is
checked before it replaces the app, and the previous version is kept beside it as
`couch-quorum.x86_64.old`. The check sends nothing about you, though GitHub sees
your IP address as any website does. Turn it off with the button at the top right.

Versions before 0.1.2 cannot update themselves: run the install command again.

### Library artwork

The download includes artwork in `Applications/couch-quorum/steam-artwork`
(`library-art/` in this repository). In Steam's Desktop Mode library:

- **Cover:** right-click Couch Quorum > Manage > Set custom artwork > `capsule.png`
- **Banner:** open its page, right-click the banner > Set Custom Background > `hero.png`
- **Logo:** right-click the banner again > Set Custom Logo > `logo.png`
- **Wide cover:** when it is first under Recent Games on the library home,
  right-click it there > Manage > Set custom artwork > `wide.png`
- **Icon:** Properties > click the square beside the name > `icon.png`

Not yet tested on a real Steam Deck. A "Can't connect to a Wayland display"
message at startup is harmless: the app then uses X11.

## Controls

| Controller | Keyboard | Action |
|---|---|---|
| D-pad / left stick | Arrows | Move |
| A | Enter | Select |
| X | F | Favorite |
| Y | R | Surprise me |
| LB / RB | Q / E | Player count |
| B | Esc | Jump to filters |

Touch: swipe to scroll, tap to open a game.

## Known problems

These come from the packs or the system, not this launcher:

- Flickering or missing artwork on Intel graphics comes from the packs' Vulkan
  renderer. Set each pack's Steam launch options to
  `VK_DRIVER_FILES=/dev/null %command%` to make it use OpenGL.
  Don't do this on a Steam Deck, which has AMD graphics.
- No gamepad in Packs 3-8: Steam needs write access to `/dev/uinput`. The
  `steam-devices` package grants it; restart after installing that.

## Development

Run from source (Godot 4.7+). Add `-- --windowed` for a window instead of fullscreen:

    godot --path .

- `data/games.json`: game facts and launch paths. Add new packs here.
- `scripts/steam_library.gd`: finds installed packs and builds Steam launch links.
  Pack 11 quits on options it doesn't know, so it doesn't get `-jbg.fromMegapicker`.
- `scripts/brand.gd`: name, colors and type. `brand/`: logo and fonts (Montserrat, OFL).
- `scripts/pack_content.gd`: reads descriptions from the installed packs.
- `scripts/stills.gd`: makes one picture per game from your packs' preview videos
  (needs `ffmpeg`; falls back to pack art). `still` in `games.json` is the time in seconds.
- `scripts/pack_art.gd`: reads pack art from your Steam install; none is bundled.
- `scripts/main.gd`, `scripts/game_card.gd`: the interface. `scripts/swipe_scroll.gd`: touch scrolling.
- `scripts/updater.gd`: finds and installs new releases.
- `library-art/make.py`: draws the Steam library artwork (needs Pillow).

Tests (none launches a game):

    godot --headless --path . --script res://tests/test_library.gd
    godot --headless --path . --script res://tests/test_ui.gd
    godot --headless --path . --script res://tests/test_updater.gd

Build (needs Godot's Linux export template, same version as the editor):

    mkdir -p build/couch-quorum
    godot --headless --path . --export-release "Steam Deck"

To release, raise `config/version` in `project.godot`, commit, and push a matching tag
such as `v0.1.3`. GitHub then builds and publishes it.

## License

GPL-3.0, see `LICENSE`. Built with [Godot](https://godotengine.org) (MIT, see
`licenses/`). Montserrat is under the SIL Open Font License (`brand/fonts/OFL.txt`).
