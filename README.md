# Ritmo Studio

A small, visible Mac agent that shows how studio time is divided between Lightroom, Photoshop and
other apps, with a dashboard only the admin can open.

It records the app name, the website name in Chrome and Safari, active/idle/processing, start and end times, how long the display is
on, and how long the mouse or pen moves. It never records full web addresses, page titles, file names, typing,
screen contents, pointer positions or clicks.

> **Status:** the database and dashboard are tested. The Mac app has not been compiled or run on a
> Mac yet, so start with one Mac.

## Install on a Mac

**Before you start:** create the Supabase project and start the dashboard, following steps 1 and 2 of
[docs/setup.md](docs/setup.md). Give the employee the [notice](docs/employee-notice.md) first.

**1. Build the app, once, on one Mac** (macOS 13 or newer):

```bash
xcode-select --install     # skip if the tools are already installed
git clone https://github.com/guilherme-maioli/ritmo-studio.git
cd ritmo-studio/agent
cp server.env.example server.env
open -e server.env         # fill in the Supabase URL and sb_publishable_ key, then save
bash scripts/build.sh
```

**2. Get a token:** in the dashboard, open **Manage**, add the employee and the Mac, and copy the token.

**3. Install:** copy the folder `agent/dist/Ritmo` to the employee's Mac (AirDrop or USB). In that
person's account, open Terminal, go to that folder and run:

```bash
bash install.sh            # paste the token when asked
```

A clock icon appears in the menu bar, and the agent starts at every login. Repeat steps 2 and 3 for
each Mac; there is no need to build again.

Updating, removing and the test checklist are in [docs/setup.md](docs/setup.md).
The full project context, for people and for Claude Code, is in [CLAUDE.md](CLAUDE.md).
