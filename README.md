# LockDockLock

<img src="Resources/AppIcon.png" width="128" alt="LockDockLock icon">

A menu bar app that keeps the macOS Dock on one display.

macOS moves the Dock to another display when you push the pointer against that
display's Dock edge. LockDockLock holds the pointer 2 points away from that edge
on every display except the one you chose, so the push never happens. If the Dock
still ends up elsewhere (after waking, reconnecting a display or restarting the
Dock), the app brings it back by briefly pushing the pointer against the right
edge itself.

## Install

Requires macOS 14 or later, on Apple silicon or Intel.

1. Download [LockDockLock.zip](https://github.com/TKrisee/macos-lockdocklock/releases/latest/download/LockDockLock.zip)
   and unzip it.
2. Move LockDockLock to your Applications folder and open it.
3. Allow it in System Settings > Privacy & Security > Accessibility.

It starts working within a couple of seconds, without a restart. Then pick a
display from the menu bar icon. Until you do, it keeps the Dock where it first
found it.

To start it automatically, turn on Launch at Login in the same menu.

## Good to know

- The chosen display is remembered when it is disconnected. Until it returns, the
  Dock can move freely.
- Edges that border another display are never blocked, so the pointer can always
  cross. A display whose whole Dock edge borders others can't hold the Dock.
- Hot corners set in System Settings stay reachable on every display. Pushing
  into one may move the Dock, in which case the app brings it back.

## Build from source

Requires a Swift 6 toolchain.

    make run        # build and start from build/
    make install    # build, copy to /Applications and start
    make test       # unit tests for the display geometry
    make self-test  # checks the real Dock; moves the pointer for some seconds

The Accessibility permission is tied to the code signature. The build script uses
your Developer ID or Apple Development certificate if there is one. With ad hoc
signing you have to grant the permission again after every build.

`swift scripts/make-icon.swift` redraws the app icon.

The self-test needs two displays and the Accessibility permission. It pushes on
each display with the guard on (the Dock must stay) and off (the Dock must move).

Log: `log stream --predicate 'subsystem == "dev.lockdocklock.LockDockLock"'`

## Release

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org).
release-please collects them in a release pull request; merging it builds, signs,
notarizes and publishes the app. This needs the repository secrets `MAC_CERT_P12`
and `APPLE_API_KEY_P8` (both base64), `MAC_CERT_PASSWORD`, `APPLE_API_KEY_ID` and
`APPLE_API_ISSUER`.

## License

[MIT](LICENSE)
