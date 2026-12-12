# Notch

A useful notch for MacBooks that don't have one. Hover it to launch your favourite apps, control music, and see WhatsApp messages as they arrive.

![Notch hover](screenshots/hover.png)

## Features

- **Hover to expand.** The notch grows when you move your mouse over it.
- **Shortcut apps.** Pick 3 apps and launch them in one click.
- **Music controls.** Shows what's playing (Spotify, Apple Music, browsers and more) with artwork, play/pause, next and previous.
- **WhatsApp messages.** New messages take over the notch for a few seconds. Click one to open WhatsApp.
- **Notch or island style.** Pick the look you like.
- **Settings and launch at login.** Everything is in one small window.

|  |  |
|---|---|
| ![Music](screenshots/music.png) | ![Message](screenshots/message.png) |

## Install

1. Download **Notch.zip** from the [latest release](../../releases/latest) and unzip it.
2. Drag **Notch.app** into your **Applications** folder.
3. Right-click **Notch.app** and choose **Open**, then **Open** again. (macOS shows a warning because the app isn't signed with a paid Apple developer account. You only need to do this once.)
4. When asked, allow **Accessibility** access: System Preferences → Security & Privacy → Privacy → Accessibility → tick **Notch**.
5. Quit Notch from the capsule icon in the menu bar and open it again.

If macOS says the app is "damaged", open Terminal and run:

```
xattr -cr /Applications/Notch.app
```

## Requirements

- macOS 12 (Monterey) or later
- For WhatsApp messages: the WhatsApp desktop app, with notifications set to **Banners** in System Preferences → Notifications & Focus

## How it works

- **WhatsApp:** Notch reads the notification banners that macOS already shows, using the Accessibility API. It is read-only, it never touches WhatsApp itself, and nothing leaves your Mac.
- **Music:** Notch uses Apple's private MediaRemote framework to read what's playing and send play/pause/skip.
- **Privacy:** Notch has no network code. It doesn't collect or send any data.

## Build from source

You need Xcode 14.2 or later.

1. Clone this repo and open the project in Xcode.
2. Press **Cmd+R** to run.
3. Grant Accessibility access when prompted. After a rebuild macOS can drop this permission, so if WhatsApp messages stop showing up, remove Notch from the Accessibility list with **−** and add it again.

### Project layout

| File | What it does |
|---|---|
| `NotchApp.swift` | App entry point, menu bar icon |
| `NotchWindowController.swift` | The floating notch window and hover tracking |
| `NotchView.swift` | The notch UI: apps, music and message views |
| `NotchStyle.swift` | Notch/island sizes and the shared app state |
| `NotchShape.swift` | The notch's shape |
| `MusicController.swift` | Now-playing info and music controls |
| `NotificationWatcher.swift` | Reads WhatsApp banners |
| `AccessibilityPermission.swift` | Asks macOS for Accessibility access |
| `SettingsWindow.swift` | The settings window |
| `LaunchAtLogin.swift` | Start at login |

## Known limitations

- Tested on macOS 12. The WhatsApp banner reading and the music framework may behave differently on newer macOS versions.
- Messages only appear while macOS shows the banner, so Focus / Do Not Disturb hides them.
- The app is unsigned, so other people see a one-time security warning (see Install).

## Contributing

Issues and pull requests are welcome.

## License

[MIT](LICENSE)
