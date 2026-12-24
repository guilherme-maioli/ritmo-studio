# Setup

## 1. Supabase (once)

1. Create a free project at supabase.com. Choose the region closest to the studio.
2. On the computer with this folder:

   ```bash
   npx supabase login
   npx supabase link --project-ref YOUR-PROJECT-REF
   npx supabase db push
   ```

   `db push` creates the tables and rules. It does not load the sample data.
3. In Supabase, under **Authentication > Sign In / Providers**, turn off **Allow new users to sign up**.
4. Under **Authentication > Users**, choose **Add user** and create your login with a long password.
5. In the **SQL Editor**, make that login the admin. The result must say one row:

   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'YOUR-EMAIL' returning user_id;
   ```

## 2. Dashboard (your computer)

```bash
cd dashboard
cp .env.example .env.local     # fill in the project URL and the sb_publishable_ key
npm install
npm start                      # opens http://127.0.0.1:4400
```

Only this computer can open that address. Under **Manage**, set the studio time zone first, then add
each employee and Mac. Each Mac's token is shown once.

To put it online later, run `npm run build` and upload `dashboard/dist` to any static host.

## 3. Build the agent (on a Mac)

On the Mac you use for building:

```bash
xcode-select --install                 # only if the tools are missing
git clone https://github.com/guilherme-maioli/ritmo-studio.git
cd ritmo-studio/agent
cp server.env.example server.env       # same URL and publishable key
swift test                             # needs full Xcode; the build itself may not
bash scripts/build.sh
```

## 4. Install (each employee's Mac)

Give the employee the notice first (`employee-notice.md`). Copy `agent/dist/Ritmo` to the Mac and, in
the **employee's own account**, run `bash install.sh` in that folder and paste the token.

The first time Chrome or Safari is in front, macOS asks whether Ritmo may control it: choose **Allow** (or
**OK**). If it was refused, turn it on under **System Settings > Privacy & Security > Automation**.

To update, first run `npx supabase db push` if `supabase/migrations` changed, then run the new `install.sh`.
macOS asks for the browser permission again after each update. If the token was mistyped or you issued a new one, run
`bash install.sh --new-token`; unsent activity is kept. To remove, run `uninstall.sh`, which also
deletes unsent activity.

## 5. Pilot checklist (one Mac, one week)

- [ ] Installing asks only for permission to control Chrome and Safari, when each is first used (a "background item added" message is normal)
- [ ] After a restart the clock icon appears and the dashboard's "Last update" changes
- [ ] Lightroom, then Photoshop, then 6 minutes away: the timeline matches
- [ ] Working only with a pen tablet counts as active
- [ ] Mouse time grows with mouse, trackpad and pen, and barely moves while only typing
- [ ] Display off (not locked) adds no screen time
- [ ] Halora, WhatsApp Web and another site, in Chrome and in Safari: the timeline matches
- [ ] Chrome Incognito shows only "Google Chrome"
- [ ] With the permission refused, the browser is still recorded and the menu says website names are off
- [ ] A long Lightroom export, hands off, shows as processing
- [ ] Wi-Fi off for 20 minutes, restart while offline, reconnect: nothing missing or doubled
- [ ] Changing the interval in the dashboard works after the next upload
- [ ] Sleep and lock add no time
- [ ] In Activity Monitor over a workday: under 50 MB memory and under 0.5% average CPU,
      also with a browser in front
- [ ] Sampling stays regular. Turn on the log, wait an hour, and look for gaps over 25 seconds:

  ```bash
  defaults write studio.ritmo.agent logTicks -bool true
  launchctl kickstart -k gui/$(id -u)/studio.ritmo.agent
  # an hour later
  awk 'p && $1-p>25 {print "gap", $1-p} {p=$1}' ~/Library/Application\ Support/Ritmo/ticks.log
  defaults delete studio.ritmo.agent logTicks
  launchctl kickstart -k gui/$(id -u)/studio.ritmo.agent
  ```

## Good to know

- Mouse time is not work time: keyboard shortcuts and studying a photo do not move the mouse. After a
  pause of a minute or more, up to about 20 seconds of movement can be missed.
- The free Supabase plan can pause a project after about a week without activity, such as a holiday.
  Resume it in Supabase. The Macs keep up to 30 days of unsent activity.
- A change of tab is noticed within about 15 seconds, so very short visits can be missed.
- Reading or video calls without touching the Mac for 5 minutes count as idle.
- An export running behind another app counts as time in the app in front.

## Development

```bash
npx supabase start             # local database with sample data; needs Docker
npx supabase test db
# For `npm run dev`, create dashboard/.env.development.local with the two .env.example values set to
# http://127.0.0.1:54321 and the publishable key printed by `npx supabase status`.
cd dashboard && npm run dev
cd dashboard && npm test
docker build -t ritmo-swift-test -f agent/Dockerfile.test agent
docker run --rm -v "$PWD/agent":/src -w /src ritmo-swift-test swift test --scratch-path /tmp/build
```
