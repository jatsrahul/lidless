# Lidless

[![Build check](https://github.com/jatsrahul/lidless/actions/workflows/build.yml/badge.svg)](https://github.com/jatsrahul/lidless/actions/workflows/build.yml)

Keep your Mac awake, even with the lid closed, from a small menu bar switch.

Made for long-running work such as Claude Code sessions, downloads, builds and
servers: close the lid, walk away, and the work keeps going. Free and open
source.

## Install

Open the Terminal app, paste this one line, and press Return:

```bash
git clone https://github.com/jatsrahul/lidless.git && cd lidless && ./install.sh
```

It asks for your Mac password once. When it finishes, a bolt icon appears in
the menu bar and Lidless is already on.

If your Mac has never built software before, a macOS window opens to install
Apple's free Command Line Tools. Let it finish, then run this:

```bash
cd lidless && ./install.sh
```

## How to use it

Look at the menu bar, top right of the screen.

| You see | It means |
| --- | --- |
| Bolt and a time, like `3h 12m` | Always On. The Mac has been held awake for that long. |
| Moon and `Off` | Lidless is off. The Mac sleeps normally. |
| Pause and `Paused` | Lidless stepped back to protect the Mac (low battery or heat). |
| Warning and `Setup needed` | The install did not finish. Run `./install.sh` again. |

Click the icon to open the menu:

- **Always On**: ticked by default. Click to untick and let the Mac sleep
  normally. Click again to turn it back on. Your choice is remembered.
- **Mac running since restart**: how long the Mac itself has been up.
- **Quit Lidless**: closes the app and puts normal sleep back.

Lidless starts by itself every time you log in. There is nothing else to set up.

## Using it with Claude Code and the Claude app

With Always On ticked, closing the lid only turns the screen off and locks it.
The Mac itself, its Wi-Fi and every open app keep running, so Claude Code keeps
working and the Claude desktop app stays reachable from your phone.

For that to hold:

- Leave the Claude app (or your terminal running Claude Code) open before you
  close the lid. Lidless keeps the Mac awake; it does not open apps for you.
- Stay on a network that does not need a new sign-in after a while.
- Keep the Mac plugged in for long stretches, so the low battery pause never
  kicks in.

## Built-in protection

A closed laptop that stays awake can get warm and will drain its battery, so
Lidless steps back by itself:

- **Low battery**: at 15% or below while unplugged, it lets the Mac sleep. It
  resumes when you plug in.
- **Heat**: if macOS reports the Mac is running hot, it lets the Mac sleep. It
  resumes when the Mac cools down.

Do not put an awake laptop in a closed bag. Leave it somewhere with airflow,
ideally plugged in.

## Terminal commands

| Task | Command |
| --- | --- |
| Install or reinstall | `./install.sh` |
| Update to the latest version | `git pull && ./install.sh` |
| Start it again after quitting | `open ~/Applications/Lidless.app` |
| Check that sleep is switched off | `pmset -g \| grep -i sleepdisabled` (1 means awake) |
| Force normal sleep back by hand | `sudo pmset -a disablesleep 0` |
| Remove completely | `./uninstall.sh` |

Run the `./` commands from inside the `lidless` folder.

## Uninstall

```bash
cd lidless && ./uninstall.sh
```

This stops Lidless, puts normal sleep back, and removes everything the
installer added.

## How it works

- macOS has a built-in power setting, `pmset disablesleep`, that stops the Mac
  from sleeping, lid closed included. Lidless switches it on while Always On
  is ticked and off again otherwise.
- That setting normally needs an administrator password each time. The
  installer adds one narrow rule (`/etc/sudoers.d/lidless`) that lets your
  user run exactly two commands without a password: `pmset -a disablesleep 1`
  and `pmset -a disablesleep 0`. Nothing else is opened up.
- The app is built on your own Mac from the source in this repo, so there is
  no download to trust and no Apple security warning.
- A login item (`~/Library/LaunchAgents/com.lidless.app.plist`) starts it when
  you log in and restarts it if it ever crashes.
- The screen still turns off as usual. Only the Mac itself stays awake.

What gets installed:

| Path | What it is |
| --- | --- |
| `~/Applications/Lidless.app` | The menu bar app |
| `~/Library/LaunchAgents/com.lidless.app.plist` | Starts it at login |
| `/etc/sudoers.d/lidless` | The password-free rule described above |

## Requirements

- macOS 11 (Big Sur) or later, Apple Silicon or Intel
- An administrator account on the Mac
- Apple's Command Line Tools (free; the installer prompts for them)

## Troubleshooting

**No icon in the menu bar.** Run `open ~/Applications/Lidless.app`. On a
crowded menu bar, macOS can hide icons behind the notch; quit another menu bar
app to make room.

**It shows "Setup needed".** The password step was skipped. Run `./install.sh`
again and enter your Mac password.

**The Mac still sleeps with the lid closed.** Check the menu: it may be paused
for low battery or heat. Then run `pmset -g | grep -i sleepdisabled`; it should
show 1 while Always On is ticked.

**The Mac will not sleep after removing Lidless.** Run
`sudo pmset -a disablesleep 0`.

## Is the code checked?

Yes. Every change is built and run on a real Mac by the build check at the top
of this page: it compiles the app, installs it, confirms sleep is switched
off, uninstalls it, and confirms normal sleep is back.

## License

MIT. See [LICENSE](LICENSE).
