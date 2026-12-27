# Project
This is a card game project in rails. The game is call Joffre, I believe this is the french name, the game is called Kaiser in english.


# Stack
This is a rails project using the default stack:
- sqlite,
- solid queue/cable/cache
- hotwired (stimulus, turbo)
- Vanilla css

# Commands
- Run linter with `bundle exec rubocop -A`
- Run test with `bin/rails t`
- Run security static analysis with `bin/brakeman --no-pager`


# Worktrees
- A `/worktrees` directory exists for agent-specific worktrees. Only the `.keep`
  file is tracked; everything else is ignored so agents can work in parallel.

# Github
- Always make sure it passes tests, linter and static analysis before considering the task done or submitting a PR. Run them in parallel.

# Changelog
- When a change is visible to players, add a line for it in the same PR: a new file `config/changelog/YYYY-MM-DD-HHMM-short-name.yml`, holding a list of `en` and `fr` (Quebec French) texts. It shows on `/changelog`, newest first.
- Get the start of the name from `TZ=America/Vancouver date +%F-%H%M`; the time sets the order within the day. Always make a new file, never add to an existing one. In a file with several lines, the newest goes first.
- Right before merging, rename the file with the current time if the day has changed or if `main` has a newer line.
- Write one plain sentence for players. Leave out admin pages, security fixes, and anything behind a feature switch (`Feature::NAMES`) that isn't on for everyone. If you can't tell, leave it out.

# French
- All French that players read is Quebec French: the site, emails, alerts, the changelog, the phone apps, the store listing. It must sound like a Quebecer wrote it, for players of all ages: natural and clear, not like France, not like a translation from English, and not slang.
- Write the French line from the idea, not word by word from the English. Read it aloud. Short full sentences ("On voit maintenant les coups un à la fois.") read better than fragments ("Une alerte quand...").
- Keep: vous, mise/miser, levée, brasseur, main, partie, score, atout, bot, place (at a table), courriel, l'application, dénoncer, réglages. Never: appli, pli, enchères, donneur, signaler, mail, robot (for a bot), "d'ici un jour".
- Before a PR with new or changed French is merged, a separate agent that did not write it (Agent tool) must proofread it. Give it only the French lines, their English, and this section, and ask what sounds like France, translated, stiff or unclear. Fix what it finds. Joe does not approve texts one by one.

# Comments
- Do not put comments unless asked.

# Flash Messages
- Use `notice: success_message(...)` for success messages
- Use `alert: failure_message(...)` for failure messages
- See `app/controllers/games_controller.rb` or `app/controllers/games/players_controller.rb` for usage examples

# Migrations
- Always consolidate migrations inside a PR unless they represent distinct steps
- Distinct steps are separate operations like creating two different tables
- If iterating on the same table (e.g., create table then rename columns), edit the original migration instead of creating additional migrations
- Example: Creating a table and then renaming a column should be a single migration with the final column names
