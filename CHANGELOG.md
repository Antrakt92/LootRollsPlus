# Changelog

## 2.1.0 — 01-Jan-2027 — See who chose Need before the numbers come in

### Live rolls

- Compact raid cards now show up to two players who chose Need, with class icons and colors. Their roll numbers appear as soon as the game reports them.
- Quick votes now stay with the right item when the Blizzard prompt closes. Rolling on another copy straight away is less likely to show a false overlapping roll or repeat the previous vote.
- Fixed cases where a stale winner marker on a Pass or an unconfirmed choice could turn an all-pass roll into a win.

### History and Summary

- The win sound now plays once when chat and the game report the same win at different times.
- History matches delayed results to the original roll more reliably. If two identical items drop together and the game gives too little information to tell them apart, their records stay separate.
- Fixed cases where players with the same short name could get credit for each other's wins, scores or equipped gear. Confirmed results and gear snapshots are better preserved through missing player details and reloads.
- My wins, search, roll rows and Summary now agree more reliably when the game updates a winner or temporarily hides player details.
- History remembers your place and expanded players when returning from Options or search. My wins also restores your place when missing results return, unless you've scrolled elsewhere.
- Compact Summary leaves more room for names and double-digit win counts beside the dice and coin icons.

### Comparisons and layout

- Click a player again to retry a timed-out inspection. Missing gear stats and vendor, Auctionator and Mastercraft prices now refresh as item data arrives, with fewer repeated requests.
- Fixed missing item quality borders in the recent list and History when the game supplies a named color.
- Resizing and switching tabs now preserve expanded rolls and your chosen dimensions more reliably. A long roll can temporarily widen the list without changing your saved width.

## 2.0.0 — 29-Dec-2026 — Compact rolls, group summaries and list styles

### Recent rolls

- Turn on **Options → List settings → Start fresh with each group** to see only the new group's rolls when you join. Earlier rolls stay in **History** by date. Changing zones or reloading in the same group keeps your rolls.
- With this option off, joining another group keeps your place in the list. With it on, the list jumps to the new group's latest drop.
- The list now starts in compact mode. Hover an item icon for details. The winner, choice and roll number stay visible. Click the die in the header to bring back item names or turn off **Hide item names** in List settings.
- Drag the bottom-right corner to change width and height, down to a single row. Compact and expanded views remember separate widths. Right-click the corner for automatic height. **Reset size** restores both widths and automatic height.
- Scroll through recent rolls with the mouse wheel. New drops keep your place. Click the up arrow to return to the newest rolls.
- **+N** counts active rolls out of view. Hover to see the items, click to bring them into view, and click **−** to collapse the expanded list.
- Gold marks your wins and blue marks active rolls. Compact rows leave more room for player names. Hover a Need warning to see why it appeared.

### Summary and window controls

- Click the bar chart for **Summary**. See each player's Need wins, Greed wins and total wins for the last tracked group. Before you have a tracked group, Summary uses the latest date with rolls.
- Summary shares the list's size and resize handle. Small windows use a die and coin for Need and Greed, with the total in gold. Scroll to see more players.
- The bar chart, sliders and list icons open or close **Summary**, **Options** and **History**. The buttons stay aligned when History expands. The title now fits at minimum width, and the window keeps its position after a reload.
- Open **List settings** from **Settings → AddOns → Loot Rolls Plus** even when the roll window is hidden. You can also open **Style** directly from Options and go back to the page you came from.
- With automatic height, **Options** and **List settings** fit their controls. **Style** leaves room for the preview. Empty History opens in a smaller window, and the roll list in History uses the space below it whenever there are no page buttons.

### Appearance and sound

- In **Options → Style**, hover over **Midnight**, **Minimal**, **Blizzard** or a color swatch to preview sample rolls. Click to apply. Choose background and border colors, set opacity from 0 to 100%, and pick a thin, thick or hidden border.
- **Darken on hover** raises opacity to at least 96% while the pointer is over the list. **Quality color** adds item-quality borders to icons. **Lock window** prevents moving and resizing.
- Hover over a list setting to see a before-and-after example using sample rolls. **Reset appearance** restores Midnight, enables quality colors and turns off hover darkening without changing your window size.
- Turn on **Win sound** for an audible cue when you win. Click **Listen** to try it.
- Summary, Options and History open above the player portrait and action bars. They use your list colors and keep a readable background even when the roll list is transparent.
- The font menu matches the height of Options and loads more Antrakt Fonts choices on first use. When a preview needs more room, Options expands away from the side menu, temporarily past the screen edge if needed. The menu stays put and the window comes back on screen when you select or cancel.
- **Listen** and **Reset size** line up in one column and fit the longer translated label. Improved font support in tooltips and fixed a saved setting that could hide the window in **Always** mode.

### Live rolls and equipment

- A timer bar shows the remaining roll time, even after you vote, when the game supplies timing data. It turns orange for the last 20%. **First Need** briefly flashes when someone picks Need while you're still deciding.
- A blue line connects the selected raid roll to its player list. The list keeps your reading position as rankings change or the game temporarily stops reporting votes.
- **Item differences** shows stat gains in green and losses in red, with gains first. Click the equipped item to switch between paired slots, such as rings, and see the differences for that slot. Saved inspections show when an empty slot was checked.
- Gear checks now include late Need voters when possible. Inspections from a previous group can no longer be attached to a new group's rolls.
- Fixed missing slot details, gear warnings and prices when the game reports an item as loaded before all its data is ready.

### History and search

- Scroll the date column and the roll list independently with the mouse wheel. History keeps your search, page and reading position when you open Options and return. Expanded results stay in place as item details arrive.
- Search handles invisible spaces in pasted text. Pressing Enter again on the same search keeps the current page.
- Winner names and Need results now agree across search, tooltips and summaries when the game confirms a player's full name. Players who share a first name stay separate.
- Partial results no longer replace a confirmed winner or an all-pass result. **My wins** remembers corrected winners after a reload.
- Fixed duplicate rolls after clearing History or joining a group. Delayed results from an earlier group stay in the archive.
- The command guide now covers `/lrplus pos`, `/lrplus reset` and `/lrplus days`. Lowering the history limit removes older entries for this character immediately and for other characters when you log in to each one.

### Maintenance and compatibility

- Split the roll list, History, settings, item requests and equipment comparisons into separate modules. They now share the same font checks, window restoration and handling of delayed item data.
- Added regression tests for group changes, raid scrolling, inspection timing, font previews, translated controls, window layers and every list color and opacity setting.
- Your saved roll history carries over. The WoW Forever client requirement and Antrakt Fonts dependency are unchanged.

## 1.7.1 — 27-Dec-2026 — Live rolls, History and equipment checks

### Live rolls

- The panel now picks up rolls already in progress after a reload or when you turn it back on, even if the loot prompt appears late.
- Fixed cases where back-to-back rolls for the same item shared votes or a cancelled roll came back. A missing prompt no longer keeps the panel checking indefinitely.
- The expanded raid list stays on screen when the loot prompt is near the bottom edge.

### History and equipment

- A partial update no longer erases a confirmed winner. **My wins** follows winner corrections, and late updates no longer bring back cleared drops.
- Run summaries count a vote once when the game confirms that a short name and a full name belong to the same player. History search also matches **ẞ** and **ß**.
- Equipment checks stay with the player you clicked, even if the group changes before the inspection finishes. Saved gear stays with that player when the game adds their surname.
- Comparisons recognize the same item even if its link text changes. Vendor, auction and disenchant prices update when item data arrives late, including when you're viewing saved gear.
- The history limit now says it counts days with rolls. Days without rolls don't count toward the limit.

### Fonts and layout

- If a font stops loading between preview and selection, Loot Rolls Plus keeps your previous settings. Labels and tooltips retry temporary font failures on the next refresh.
- Fixed lingering tooltips when switching views or resizing the window. Hidden rows now release cleared history entries.

## 1.7.0 — 26-Dec-2026 — Run summaries, player search and First Need

### Live rolls

- Hover a player to see their Need, Greed and Pass counts for this run, including how many items they won with Need or Greed.
- Turn on **First Need** in Options to highlight the panel when someone picks Need. The highlight ends when you vote. It's off by default.
- After you vote, hover the item icon beside the remaining rolls to see what's being rolled for.
- Fixed a case where voting before the first screen update made the panel disappear. When two identical items drop in quick succession, the second panel no longer inherits the first item's votes or position.
- Reduced overlap between roll panels, the expanded raid list and Pawn when the game temporarily stops reporting a loot window's position.

### History and equipment

- Click a dungeon or raid name in **History** to see everyone's choices and wins for that run. Separate runs stay distinct, and the totals keep updating across midnight.
- Search across dates for any participant, including players who lost. Turn on **Need only** to narrow the results to Need rolls. You can combine this with **My wins**.
- Click a player's **Lost** result to compare the drop with their recorded gear. If no gear was saved for that roll, History says so.
- Corrected rolls now appear in the right order. Imported results show the winner once, and pending choices no longer count as losses.
- Fixed cases where players with the same name could share results or equipment after a reload. Late inspection replies for a previous winner are ignored.
- Item comparisons still show the vendor price when Auctionator's price lookup is unavailable.

### Fonts and layout

- With a compatible version of Antrakt Fonts, Shift-click **Font** to search and compare fonts. A regular click opens the usual list.
- Loot Rolls Plus checks whether a shared font can display the characters in a name or label and switches to a fallback when needed.
- The window stays on screen after UI scale changes and `/lrplus pos`. Opening History near the left edge no longer shifts the roll list permanently.
- Fixed clipped option labels and added space between search text and the icons on either side. Added translations for the new controls and run summaries.

## 1.6.8 — 20-Dec-2026 — Live rolls, equipment and History

- The live panel stays visible when you vote as soon as the loot prompt appears.
- Missing votes and winner names can now reappear even if the game sends no further update. Players with the same name stay separate when their identities are temporarily hidden.
- The panel follows the loot prompt more reliably after a UI scale change or a brief interruption in position updates.
- In raids, the winner gets priority for equipment checks. If the winner is out of reach, checks continue for other players who chose Need. Corrected player details replace outdated requests.
- A Need warning no longer restarts a timed-out equipment comparison. The item still appears if its details arrive late.
- History search now handles pasted item links alongside player names, recognizes more kinds of spaces and skips repeated words.
- If the game's dialog font can't display the selected language, the Clear History confirmation uses the client's language.

## 1.6.7 — 16-Dec-2026 — Live rolls and player names

- The live panel checks again if the game temporarily stops reporting a drop or its votes.
- Switching the panel off and on no longer brings back cancelled rolls. The addon also keeps fewer old cancellations in memory.
- Repeated roll notifications no longer trigger name-only equipment checks when the game has hidden a player's identity.
- Equipment checks now work when several players have hidden first names but the game still confirms their distinct full names.
- Short names and **My wins** now use the game's surname separator, so players who share a first name are easier to tell apart.
- History search switches to a compatible font as you type and restores your chosen font when possible.
- Fixed missing full and partial disenchant estimates when Mastercraft uses Italian.
- The live panel keeps working if Pawn can't report the position of its upgrade indicator.

## 1.6.6 — 15-Dec-2026 — Equipment checks

- Fixed a bug in 1.6.5 that could block equipment checks when the game hid a player's first name but still reported their full name and matching surname. Loot Rolls Plus still skips the check if it can't tell two players apart.

## 1.6.5 — 15-Dec-2026 — Player names and group visibility

- Use the full character name for equipment checks when the game reports the surname separately. This also avoids looking up the same name twice.
- Skip name-only inspections when two players share a name, even if the game temporarily hides one player's roll choice.
- Correct your class in imported History when a teammate's short name in Dungeon Quest Atlas caused a false Need warning.
- Keep the roll window from flashing open or disappearing in **In a group** mode when group status is temporarily unavailable.

## 1.6.4 — 14-Dec-2026 — Winner corrections and dungeon history

- When the game corrects a winner, late results from the previous winner no longer overwrite the new player's class, choice or score.
- Avoid inspecting the wrong player when the winner's identity is temporarily hidden and another player has the same name.
- Check all recorded drops in Dungeon Quest Atlas when restoring classes, even if its log has gaps.
- If the game cannot identify the new dungeon, retry on the next drop instead of assigning loot to the previous visit.
- Keep loading History and My wins if the game cannot report your class.
- A typo after `/lrplus` no longer hides or opens the roll window. The command on its own still toggles it.

## 1.6.3 — 13-Dec-2026 — Player matching and History

- Keep live rolls and History from attributing a score or gear to the wrong player when names match and the game temporarily hides player details. Reopening the live panel preserves these checks.
- Ignore class and level readings if another player takes the same group slot during a roster update.
- Fix false matches in My wins and imported class details when only a first name is available.
- Keep separate dungeon visits apart after a reload if the saved visit is out of date.
- Preserve the roll window and History sizing when the screen resolution or UI scale changes during a drag. Automatic sizing now reuses the list of recent rolls.
- Update price labels on open comparisons when switching languages. If the vendor price lookup fails, the item tooltip still opens.

## 1.6.2 — 12-Dec-2026 — Roll results and gear comparisons

- Retry missing player and winner details when the game temporarily hides them, so History can recover the winning roll even without another loot update.
- Avoid showing the wrong class or equipped item when players share a first name and the game hides a surname or part of the group roster.
- Keep the Game language label readable when the selected language uses a different alphabet from the game client.
- Keep buttons and roll panels usable when the game cannot measure text width.

## 1.6.1 — 11-Dec-2026 — Maintenance

- Use the same checks for game API responses across roll tracking, History, and gear comparisons, while preserving the distinction between an empty slot and unavailable equipment data.
- Share click handling across the settings, font picker, raid roster, and comparison panels. Each panel keeps its existing rules for closing.

## 1.6.0 — 10-Dec-2026 — Languages and fonts

- The interface follows the game language by default. Choose a different language or font in Options or WoW's AddOns settings. Hover to preview, click to apply, and star your favorite fonts.
- Language and font lists open next to Options, grow as you resize the window, and scroll when there are more choices than fit.
- Antrakt Fonts is now a required CurseForge dependency. Game fonts are still available, and mixed-script player and item names pick a font with the right characters.
- Keep votes and results with the right roll when the game repeats a start event or reuses an ID. A late result from an earlier roll no longer closes the new panel after you vote.
- Recover rolls saved outside boss encounters and match Cyrillic names in History regardless of case.
- Read the disenchant estimate when Mastercraft changes the order of its tooltip sections.

## 1.5.0 — 10-Dec-2026 — Active rolls and minimap access

- Choose **Always**, **In a group**, or **Active rolls only** in the addon's Options or WoW's AddOns settings. Existing settings that hid the window outside a group carry over to **In a group**.
- Open History from WoW's AddOns settings even when the roll window is hidden. Enable the optional minimap button in either settings panel, then left-click for History or right-click for Options. Both panels keep the same preferences and use localized display controls.
- **Active rolls only** shows choices next to ongoing loot prompts and keeps recording History. The panel stays after you vote and closes when the roll ends, including when the game confirms the outcome before it reveals the winner's name.
- Keep live choices attached to the right drop when the game repeats a start event, temporarily hides the item or timer, or quickly reuses an ID for the same item. This also fixes rapid ID reuse when results come through loot chat.
- Preserve confirmed outcomes through panel toggles and changing zones. Clearing the game's loot history discards old result associations.
- Keep known votes and scores in History after reloading the UI. Recover late item links, start times and winner details when they match one saved drop. Leave ambiguous matches untouched.
- Retry gear warnings for displayed rows when item data becomes available or the request queue frees up. Avoid repeated requests for unavailable metadata and skip work for hidden recent rolls.
- Close the previous equipment comparison when you switch History dates. Reposition open comparison cards when you reset the roll window with `/lrplus pos`.

## 1.4.9 — 09-Dec-2026 — Roll tracking and equipment checks

- Match unfinished rolls to the original drop after reloading the UI, even when the game reuses the roll ID.
- Keep cancelled rolls hidden when the live panel is turned back on.
- Keep equipment checks tied to the correct player and retry eligible checks displaced by a winner's inspection.

## 1.4.8 — 08-Dec-2026 — Roll history and equipment comparisons

- Preserve known votes and recover late details for completed rolls after reloading the UI.
- Keep delayed inspection results from interfering with a new equipment comparison after changing zones.
- Keep equipment comparisons clear of Pawn and other loot prompts, and bring them back when there is room.

## 1.4.7 — 05-Dec-2026 — Winner details and loot panel placement

- Keep the winner’s roll and class when another player has the same name and the game provides the winner’s exact identity.
- Keep live roll panels clear of Pawn and Blizzard loot prompts when those windows briefly lose their vertical position.
- Skip gear warnings and equipment checks for incomplete item links.

## 1.4.6 — 03-Dec-2026 — Roll details and panel placement

- Recover temporarily hidden roll numbers, classes, and winner details in the live panel and History.
- Keep an equipment slot click tied to the comparison you pressed, even if the snapshot changes before release.
- Keep the live panel and expanded raid list clear of Pawn and Blizzard loot prompts when the game temporarily stops reporting vertical positions.

## 1.4.5 — 03-Dec-2026 — Roll tracking and equipment checks

- Restore votes when the live panel is turned back on and recover from temporarily unavailable roll data. Keep identical drops separate and prevent finished rolls from reopening.
- Keep known votes in History while the game fills in missing participants and winner details.
- Keep clicks on History dates and raid rosters tied to the row you pressed. Keep equipment comparisons tied to the selected player.
- Update gear warnings when item data arrives late. Skip automatic equipment checks when the game corrects a vote or changes the winner.

## 1.4.4 — 30-Nov-2026 — Live votes after choosing

- Keep group votes visible and updating after you choose Need, Greed, or Pass. The panel closes when the item is awarded, the roll is canceled, or the timer expires.

## 1.4.3 — 29-Nov-2026 — Roll tracking and comparison fixes

- Keep votes with the right roll when the game reuses an ID, restarts the countdown, or reports an old result late.
- Keep clicks tied to the item or player you pressed, even if the list changes before you release the mouse.
- Place the equipment comparison in free space when Pawn or the loot window blocks the usual position on a narrow screen.
- Restore your character’s class in imported history when Forever supplies the surname separately.

## 1.4.2 — 28-Nov-2026 — Loot roll and history fixes

- Keep votes with the right item when the game reuses a roll ID, briefly reports the previous item, or the live panel is turned back on after a roll starts.
- Keep equipment comparisons working when group members change positions. Preserve a complete two-slot snapshot when it agrees with the gear already seen at the drop.
- Keep localized roll results readable. History search now matches accented names such as Łukasz and Ćwiek regardless of case.
- Clear pending equipment checks for deleted rolls when you clear History.

## 1.4.1 — 26-Nov-2026 — Loot roll and inspection fixes

- Keep votes with the right item when the game reuses a roll ID or briefly shows an old item link.
- Keep History and Options open across group changes when you opened them while the roll window was hidden.
- Retry incomplete two-slot equipment checks for winners. Let blocked inspections wait while other gear can be read.

## 1.4.0 — 24-Nov-2026 — History search and raid filters

- Search all saved dates by item, winner, dungeon, or drop source. Paste an item link or combine the search with **My wins**.
- Click **Need**, **Greed**, or **Pass** in the expanded raid list to focus on that choice. The selection stays in place while roll data is temporarily unavailable.
- Use the day–month–year format throughout History and on saved equipment tooltips, for example `24-NOV-2026`.
- Keep new drops separate when WoW reuses a roll ID, and keep canceled rolls from reappearing after the live panel is enabled.
- Retry incomplete winner inspections and free item-loading slots as soon as requests finish.

## 1.3.5 — 23-Nov-2026 — Loot roll recovery and inspection

- Keep drops and votes separate when WoW reuses a roll ID or delivers the item link late.
- Skip expired equipment inspections and avoid inspecting the wrong player when names are ambiguous.
- Retry loading item data for live rolls when the request queue has room.
- Keep dungeon visits separate when restoring archived history.

## 1.3.4 — 22-Nov-2026 — Loot history and inspection fixes

- Recover missing drops and updated winners after incomplete loot history responses.
- Avoid inspecting the wrong player when names are ambiguous and discard expired inspection results.
- Recover player classes from linked names in Dungeon Quest Atlas history.
- Keep the expanded raid roster clear of loot prompts at the edge of the screen.
- Restore delayed Mastercraft disenchant estimates and recognize Chinese price labels.

## 1.3.3 — 20-Nov-2026 — Roll updates and equipment comparisons

- Recover live rolls and history after delayed game updates. Keep canceled rolls hidden when the live panel is toggled, and keep repeated chat results from spilling into the next roll for the same item.
- Preserve full player names when importing history and use them to find eligible group members for inspection.
- Retry equipment comparisons when inspection or item data is temporarily busy. Stack the two tooltips when the game window is too narrow to fit them side by side.

## 1.3.2 — 19-Nov-2026 — AddOns list

- Show Loot Rolls Plus under Antrakt92 in the in-game AddOns list.

## 1.3.1 — 18-Nov-2026 — Loot history and live panels

- Keep ambiguous names out of My wins and recover confirmed results when the game briefly returns incomplete or outdated loot data.
- Keep canceled rolls from reappearing and avoid inspecting a player by name when the game hides the winner's identity.
- Use verified player levels for live armor warnings and reposition roll panels when the game window changes size.
- Show when item data is unavailable instead of leaving the tooltip stuck on Loading.

## 1.3.0 — 17-Nov-2026 — My wins in History

- Filter a day's loot history to the items your current character won.

## 1.2.1 — 16-Nov-2026 — Roll results and panel placement

- Keep back-to-back rolls on identical items separate. Preserve known roll numbers when the game temporarily hides them and clear old numbers when the choice changes.
- Recover late winners in History after a reload, import older records even when the original history has gaps, and hide the scrollbar when all rows fit.
- Keep roll panels, expanded raid lists and equipment tooltips clear of nearby loot buttons and Pawn when space allows. Shorten the visible raid list on crowded screens while keeping every player accessible by scrolling.
- Refresh Mastercraft's disenchant estimate when item data finishes loading. Retry incomplete two-slot equipment checks for winners while preserving earlier gear if a known slot changed.

## 1.2.0 — 15-Nov-2026 — Equipment slots and roll tracking

- Click the equipped item tooltip to switch between two matching slots when both are known.
- Preserve saved equipment when the game confirms a roll. Label gear inspected now and retry the winner when an earlier Need inspection could not finish.
- Keep live votes and equipment attached to the right roll and player when events arrive late, rolls are canceled, or identical items drop together.
- Move live roll panels and equipment tooltips away from Pawn and nearby loot prompts when space allows. Use vertical space when neither side can fit the roll panel.

## 1.1.2 — 15-Nov-2026 — Loot roll panel placement

- Place live roll panels to the left of the loot prompt when there is room, leaving space for Pawn’s comparison on the right.
- Keep the expanded raid list beside the left panel or above or below it when space is tight.

## 1.1.1 — 15-Nov-2026 — Duplicate loot rolls

- Fix duplicate rows marked “Overlapping rolls” when the loot prompt and the game’s loot history report the same drop at different times.

## 1.1.0 — 15-Nov-2026 — Saved equipment comparisons

- Save matching equipment when a player who chooses Need or wins a recent drop can be inspected. Open the roll later in History to see the saved item.
- Open History and Options inside the roll window. Resize the window once and use the same height across all views.
- Restore a hidden window from Settings → AddOns → Loot Rolls Plus or with `/lrplus show`.
- Place warning dots next to the roll result and show the Loot Rolls Plus icon in game.

## 1.0.0 — 15-Nov-2026 — First Loot Rolls Plus release

- See Need, Greed and Pass as the game reports them. Party panels show individual choices, and raid panels open a scrollable breakdown for each drop.
- See class icons and colors, confirmed winners, and warning dots for unusual armor or equipment a class cannot use.
- Click a player in a live roll to see the item in the matching equipped slot. Click a saved roll for side-by-side item tooltips.
- Keep per-character loot history grouped by dungeon or raid visit. Import existing per-character history from Loot Rolls Inspector.
- Show available Vendor, Auctionator and Mastercraft values on the dropped item in comparisons.
- Preview group and raid panels with `/lrplus demo party` and `/lrplus demo raid`.

## Loot Rolls Inspector upstream history

## 1.2.2

### English
- Updated the interface version (16001) for the official launch client, so the addon no longer shows as "Incompatible".

### Español
- Actualizada la versión de interfaz (16001) para el cliente del lanzamiento oficial, para que el addon ya no aparezca como "Incompatible".

## 1.2.1

### English
- Fixed item icons not showing (question mark instead) since the official launch: the addon now uses the newer `C_Item` API, with the old functions kept as fallback.

### Español
- Corregido que los iconos de los objetos no aparecieran (salía una interrogación) desde el lanzamiento oficial: el addon usa ahora la API `C_Item`, manteniendo las funciones antiguas como alternativa.

## 1.2.0

### English
- New **Options** panel: open it with the "Options" button in the window or with `/lri config`.
- New option: hide the window automatically when you are not in a group (it shows again when you join a party or raid).
- Loot history is now saved **per character**. Settings (window position, options, days kept) are still shared across the account.
- Your existing history is moved to the first character you log in with after updating.
- Note: restart the game fully after updating (`/reload` is not enough).

### Español
- Nuevo panel de **Opciones**: se abre con el botón "Opciones" de la ventana o con `/lri config`.
- Nueva opción: ocultar la ventana automáticamente cuando no estás en grupo (vuelve a aparecer al entrar en un grupo o banda).
- El historial de loot ahora se guarda **por personaje**. Los ajustes (posición de la ventana, opciones, días guardados) siguen siendo comunes a toda la cuenta.
- El historial que ya tenías pasa al primer personaje con el que entres tras actualizar.
- Nota: reinicia el juego del todo tras actualizar (`/reload` no basta).

## 1.1.0
- Initial public release / Primera versión pública.
