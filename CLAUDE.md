# Ritmo Studio

Context and step-by-step guide for Claude Code and for the studio admin. This repository is
**public**: never commit keys, tokens, passwords, emails, the Supabase project ref or employee names.

## What this is

A photo studio wants to see how working time is divided between Lightroom, Photoshop and other apps.
The purpose is **productivity trends, not payroll**. Three parts:

```
Employee Mac: Ritmo.app -> local SQLite queue -> Supabase ingest() -> Postgres
Admin Mac:    dashboard in the browser -> admin login -> Supabase
```

| Folder | What it is |
|---|---|
| `agent/` | Mac menu-bar app in Swift, plus build, install and uninstall scripts |
| `supabase/` | Database tables, security rules, functions and their tests |
| `dashboard/` | Admin website (Vite, React, TypeScript), run locally |
| `docs/` | `setup.md` (full guide and pilot checklist), `employee-notice.md` (English, Portuguese and Spanish) |

## The three Macs

| Mac | Role | Needs the repository? |
|---|---|---|
| Admin | Runs the dashboard and builds the agent. **Not tracked: never run `install.sh` here.** | Yes |
| Employee 1 | Runs the agent only | No, only the built `Ritmo` folder |
| Employee 2 | Runs the agent only | No, only the built `Ritmo` folder |

If it is not clear which Mac this is, ask before running anything.

## Status

Update this list as steps are completed.

- [x] Database and dashboard built and tested against a local Supabase
- [x] Tracking, queue and upload code (`RitmoCore`) tested on Linux
- [x] Version 1.2 written: dashboard in English, Spanish and Portuguese (Brazil); website names
- [ ] Online Supabase confirmed: five migrations applied, sign-up off, admin login created
- [ ] Dashboard running on the admin Mac
- [ ] **First build of the Mac app.** `agent/Sources/RitmoAgent` has only been syntax-checked, never
      compiled or run, so expect possible compile errors
- [ ] Employees given the notice
- [ ] Agent on employee Mac 1, tested for a week with the checklist in `docs/setup.md`
- [ ] Agent on employee Mac 2

## Step by step

### A. Supabase (once, in the browser)

1. In the project's **SQL Editor**, check the database. Expect five rows, ending in 01 to 05:
   ```sql
   select version from supabase_migrations.schema_migrations order by version;
   ```
   If any are missing, run this in the repository folder (needs Node.js):
   ```bash
   npx supabase login
   npx supabase link --project-ref YOUR-PROJECT-REF
   npx supabase db push
   ```
2. In **Authentication**, turn off **Allow new users to sign up**. Under **Users**, add the admin's email
   and a long password.
3. Make that login the admin. It must return one row:
   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'YOUR-EMAIL' returning user_id;
   ```
4. In **Project Settings > API Keys**, copy the key starting with `sb_publishable_`. The URL is
   `https://YOUR-PROJECT-REF.supabase.co`. Never use the secret or service_role key.

### B. Admin Mac

1. Install the tools: run `xcode-select --install`, then install Node.js LTS from nodejs.org. Reopen
   Terminal and check `git --version` and `node --version` (24 or a newer LTS).
2. Download the project:
   ```bash
   cd ~
   git clone https://github.com/guilherme-maioli/ritmo-studio.git
   ```
3. Start the dashboard:
   ```bash
   cd ~/ritmo-studio/dashboard
   cp .env.example .env.local
   nano .env.local          # URL and publishable key; Ctrl+O, Enter, Ctrl+X
   npm install
   npm start                # opens http://127.0.0.1:4400; keep this window open
   ```
   Sign in, open **Manage** and set the studio time zone. Another day, only `npm start` is needed.
4. Build the agent in a second Terminal window:
   ```bash
   cd ~/ritmo-studio/agent
   cp server.env.example server.env
   nano server.env          # the same URL and key
   bash scripts/build.sh    # must end with "Done"
   ```
   The result is the folder `~/ritmo-studio/agent/dist/Ritmo`.

### C. Each employee Mac (macOS 13 or newer)

Finish the first Mac and its test week before starting the second.

1. Give the employee the completed `docs/employee-notice.md` **before** installing.
2. On the admin Mac, in the dashboard under **Manage**, add the employee, then their Mac. Copy the token:
   it is shown once, and every Mac needs its own.
3. Copy `agent/dist/Ritmo` from the admin Mac to **Downloads** on the employee's Mac (AirDrop or USB). Git,
   Node.js and this repository are not needed there.
4. In the **employee's own macOS account**, without `sudo`:
   ```bash
   cd ~/Downloads/Ritmo
   bash install.sh          # paste the token; nothing appears while pasting
   ```
5. The first time Chrome or Safari is in front, macOS asks whether Ritmo may control it: **Allow**.
6. Check for the clock icon in the menu bar and, in the dashboard, that the Mac was seen just now.

### Later

- **Update:** on the admin Mac, `git pull`. If `supabase/migrations` changed, run `npx supabase db push`
  first. Then run `bash scripts/build.sh` in `agent`, copy the new folder to each Mac and run `install.sh`.
  The token and unsent activity are kept.
- **Replace a token:** `bash install.sh --new-token`.
- **Remove:** `bash uninstall.sh`, which also deletes unsent activity.

## Troubleshooting on an employee Mac

```bash
launchctl print gui/$(id -u)/studio.ritmo.agent | grep -E 'state|last exit'
log show --last 10m --predicate 'process == "Ritmo"' | grep 'Ritmo:'
```

| Menu shows | Meaning |
|---|---|
| Not set up | Token or server settings missing: run `install.sh` again |
| Offline | Activity is saved on the Mac and is sent later; no action needed |
| Website names off | Turn Ritmo on for the browser in System Settings > Privacy & Security > Automation |
| Not authorized | Token wrong or revoked, or the publishable key is wrong |

Files: `~/Applications/Ritmo.app`, `~/Library/LaunchAgents/studio.ritmo.agent.plist` and
`~/Library/Application Support/Ritmo/` (token, queue).

## Decisions to keep

- **Visible, never hidden.** Menu-bar icon, and employees are told first. If what is recorded changes,
  update `docs/employee-notice.md` and the "What is recorded" window in `main.swift` in the same commit.
- **Recorded:** app name, website name in Chrome and Safari, active/idle/processing, start and end times, display on or off, and seconds of
  mouse or pen movement. **Never:** full web addresses, page titles, searches, other tabs, file names, keystrokes, screenshots, pointer
  positions or clicks.
- Websites: the address is cut to the site name on the Mac (`Site.swift`), and `ingest` drops anything else.
  Chrome Incognito is skipped. Safari private windows cannot be detected, and the notice says so.
- **Active** is the main number. Mouse time is extra detail, not a measure of work.
- Idle starts after 5 minutes without input, counted back to the last input. Shorter pauses are active.
- Processing means Lightroom or Photoshop in front, no input, and at least half a CPU core in use.
- Sleep, lock and logout are not recorded. Screen time is unlocked time with the display on.
- Data is saved on the Mac first and uploaded every 10 minutes (5 to 60, set in the dashboard). On failure
  it retries after 1 minute, doubling to 30. The queue keeps up to 30 days or 80,000 rows.
- Segment ids are created on the Mac, so a repeated upload never counts twice.
- The Mac can only call `ingest()` with its own token. Only users in `admins` can read data. Tokens are
  stored as hashes. Unknown tokens get 403, not 401: a 401 crashes Swift's networking library on Linux.
- Activity is kept for 15 days (today and the 14 before it, in the studio time zone); older data is deleted every
  night. `RETENTION_DAYS` in `dates.ts` must match `private.purge_old_segments()`. There is no month view.
- "Right now" in the overview shows what each Mac last uploaded, so it lags by the upload interval plus 5 to 10
  minutes. It says **Active**, never "working": work away from the Mac does not show. `statusOf` has the rules.
- Targets to check in the pilot: under 50 MB of memory and under 0.5% average CPU.

## Working on the code

- Dashboard text lives in `dashboard/src/i18n.ts`; every text needs all three languages.
- Put logic in `RitmoCore` (testable, no macOS imports); keep `RitmoAgent` a thin layer over macOS.
- Never edit a migration that has been pushed; add a new file in `supabase/migrations`.
- New Postgres functions must revoke public access and grant it explicitly. `security_test.sql` checks
  that anonymous callers can run only `ingest`.
- `supabase/seed.sql` is sample data for local use only.
- Never ask for tokens or passwords in chat; the admin types them into the script or browser.

```bash
cd agent && swift test                          # on a Mac; needs full Xcode
npx supabase start && npx supabase test db      # needs Docker
cd dashboard && npm test && npm run build
```

Testing the Swift core on Linux is described in `docs/setup.md`.
