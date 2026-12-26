# Ailiak for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that puts the live [Ailiak](https://ailiak.com) desk on the bar. Click the paper plane, type a task, press Enter. Focus the field to see today’s list. Unfinished tasks from earlier days, and unscheduled ones, show the same gentle nudge as the site. The month calendar stays hidden until you press Show calendar.

![Ailiak on the Omarchy bar](preview.png)

## Install

```bash
omarchy plugin add https://github.com/fire1/omarchy-ailiak.git --enable
```

Then place it on the bar if it is not already there:

```bash
omarchy bar put fire1.ailiak --section right
```

Update later with:

```bash
omarchy plugin update fire1.ailiak
```

## Token

1. Open [ailiak.com](https://ailiak.com) → Studio → Tokens
2. Create a personal `ailiak_…` token
3. Open the plugin, focus the field, paste the token, save

The token is stored in `~/.config/ailiak/omarchy-plugin` (mode 0600). The plugin talks to `https://api.ailiak.com/mcp`.

## Use

| Input | Action |
| --- | --- |
| Left-click | Open or close the desk panel |
| Enter | Add the typed task |
| Click a task | Mark it done |
| Show calendar | Browse another day |

Same slash commands as the website, except `/draft`:

- `/title`, `/help`, `/details`
- `/from` / `/date` (`today`, `tomorrow`, `MM-DD`, `YYYY-MM-DD`)
- `/todo` (tomorrow)
- `/estimate`, `/spent`
- `/done`

Plain text with no date command lands on the selected day (today by default).

## Past tasks

When today still has unfinished tasks from earlier days, or open tasks with no day, the panel shows **A gentle nudge**:

- **Bring to today** moves them onto today
- **Park in pool** clears their day
- **Quick clean** moves them to trash
- **Review in Studio** opens [ailiak.com/studio/day](https://ailiak.com/studio/day)
- **×** hides the nudge until tomorrow

## Requirements

- Omarchy with the shell plugin API
- Python 3 for `bin/ailiak-mcp`
- An Ailiak account and a personal Agent token

## Tests

```bash
node test/compose.test.js
node test/model.test.js
node test/helper.test.js
```

## Remove

```bash
omarchy plugin remove fire1.ailiak --yes
```

## License

MIT
