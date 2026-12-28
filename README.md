# Ailiak for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that puts the live [Ailiak](https://ailiak.com) desk on the bar. Click the paper plane, type a task, press Add. Focus the field to see today’s list. Unfinished tasks from earlier days, and unscheduled ones, show the same gentle nudge as the site. The month calendar stays hidden until you press Show calendar.

![Ailiak](assets/full-logo.svg)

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

From a local checkout, copy the files into the installed plugin and reload the shell:

```bash
bin/update.sh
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
| Space | Start or stop voice input, when the task field is not focused |
| Alt+L | Switch to the next voice language |
| / | Focus the task field, if it is not already focused |
| Enter | New line in the task field |
| Ctrl+Enter | Add the typed task |
| Add | Add the typed task |
| Click a task | Mark it done |
| Show calendar | Browse another day |
| Help icon | Show command and hashtag help |
| Mic icon | Start or stop voice input |
| Language code | Choose among the languages enabled on your Ailiak profile |

Slash commands in the task field are bold. Under the field, the help icon sits in front of the common commands; click a command to insert it. Hashtag suggestions sit on the next line. The mic pill and Add sit on the right of the command row.

Tap the mic and speak, then tap it again to stop. The mic and language code share one pill, as on ailiak.com. The code lists only the languages enabled on your Ailiak profile; tap it to switch. Those profile settings are cached in `~/.config/ailiak/omarchy-plugin-settings`. Speech is transcribed locally with Voxtype and written into the task field. Start with the language’s mark word to set fields. In English that is **add**:

- `add title Tea break`
- `add date tomorrow`
- `add from friday`
- `add title Tea break date tomorrow`

In Bulgarian the same fields are `добави заглавие`, `добави дата`, and `добави от`. The plugin rewrites those spoken words into `/title` and `/from` before the task is saved, so the desk stores the same slash commands the website uses.

Skip the mark word to dictate plain text.

English dictation uses the Voxtype model already installed. Another language needs a multilingual Whisper model. If that model is missing, the panel shows **Install**; tap it to download `base` with Voxtype. The first recording in that language adds a Voxtype profile named `ailiak-` plus the language code.

```bash
bin/ailiak-voice ready bg
bin/ailiak-voice install bg
```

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
- Python 3 for `bin/ailiak-mcp` and `bin/ailiak-voice`
- Voxtype, for the mic
- An Ailiak account and a personal Agent token

## Tests

```bash
node test/compose.test.js
node test/model.test.js
node test/helper.test.js
node test/voice.test.js
node test/voice-helper.test.js
```

## Remove

```bash
omarchy plugin remove fire1.ailiak --yes
```

## License

MIT
