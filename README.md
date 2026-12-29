<p align="center">
  <img src="media/icon.png" alt="Loot Rolls Plus logo" width="112" height="112">
</p>

<h1 align="center">Loot Rolls Plus</h1>

<p align="center">Live loot rolls, equipment checks and group history for WoW Forever.</p>

<p align="center">
  <a href="https://github.com/Antrakt92/LootRollsPlus/releases/latest"><strong>Download</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/loot-rolls-plus"><strong>CurseForge</strong></a>
  · <a href="https://github.com/Antrakt92/LootRollsPlus/issues"><strong>Report a problem</strong></a>
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/LootRollsPlus/releases"><img src="https://img.shields.io/github/v/release/Antrakt92/LootRollsPlus?label=release&amp;color=22c55e" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-3b82f6" alt="WoW Forever">
</p>

<p align="center">
  <a href="#live-rolls-and-history">Features</a>
  · <a href="#installation">Install</a>
  · <a href="#commands">Commands</a>
</p>

![Recent rolls with class icons, winning choices and Need warnings](media/roll-list.png)

## Live rolls and history

- **Party** shows who picked Need, Greed or Pass. Hover a player for their earlier choices and wins in this run. After you vote, hover the item icon beside the remaining rolls to see the drop.
- Turn on **First Need** in Options to highlight the panel when someone picks Need while you're still deciding.
- **Raid** shows totals and the leading Need rolls. A blue line marks the roll and its open player list. Click **Need**, **Greed**, or **Pass** to filter the list. The range in the header follows the filter as you scroll.
- **Equipment:** click a player on an equippable drop to inspect the matching slot. Click the equipped item tooltip to switch slots when both are known. Hover the game's item icon to see the drop.
- In **History**, click a dungeon or raid name to see everyone's choices and wins for that run. Hover a drop for participants or click to compare equipment.
- **Item differences** compares the two items on screen, with stat gains first and losses below. Click the equipped item to compare the other slot for paired items such as rings.
- **Search** finds items, players, dungeons and drop sources across dates. Enter a player's name and turn on **Need only** to include their losing Need rolls. Click a matching loss to see their gear if it was recorded. **My wins** still filters by your own wins.
- **Need warnings:** red marks equipment the class cannot use. Orange marks armor below its usual tier. The game determines the winner.

![Live party choices to the left of the in-game loot prompt](media/live-party-roll.png)

Choices and numbers appear as the game reports them. Loot Rolls Plus tries to inspect players who choose Need and the winner while the drop is recent. History shows the saved equipment when the inspection succeeds. Auctionator and Mastercraft can add prices to the dropped item's comparison tooltip.

![History showing winning rolls, class icons and a date selector](media/history.png)

## Roll list

Open **List settings** from **Options** or **Settings → AddOns → Loot Rolls Plus**.

- Turn on **Start fresh with each group** to start a new list the next time you join a group. Previous rolls stay in **History** by date.
- New profiles start with item icons. Click the die in the header to show item names or switch back. Hover an icon for details. Gold marks your wins and blue marks active rolls.
- Scroll the list or History with the mouse wheel. While you browse older rolls, new drops keep your place. Click the up arrow to return to the newest rolls. **+N** shows how many active rolls are out of view. Click it to jump back and expand the list if needed.
- Click the bar chart for **Summary**, the sliders for **Options**, or the list for **History**.
- **Summary** shows who won by Need or Greed in the latest tracked group. It shares the list’s size. In a narrow or short window, the die and coin show Need and Greed wins. The gold number is the total. Scroll with the mouse wheel to see more players. Before the first group is recorded, the summary shows the most recent date with rolls.
- Drag the bottom-right corner to resize the list down to a single row. Compact and expanded lists remember their widths separately. Right-click the corner to restore automatic height. **Lock window** prevents moving and resizing.
- In **Options → Style**, hover over Midnight, Minimal, Blizzard or a color swatch to preview it. Click to apply it. Drag the slider to adjust opacity. **List settings** also lets you darken the list on hover or play a sound when you win.

## Installation

For **WoW Forever 1.60.1**. The CurseForge app installs Antrakt Fonts as a required dependency. For manual installation, extract the addon ZIP from GitHub Releases into `Interface/AddOns` and install the Forever build of Antrakt Fonts for additional font choices. Restart the client for a first installation.

To import saved per-character rolls, open the game once with Loot Rolls Inspector and Loot Rolls Plus both enabled. You can disable Loot Rolls Inspector after the import.

Choose **Always**, **In a group**, or **Active rolls only** under **Roll window display** in Options or **Settings → AddOns → Loot Rolls Plus**. In active-roll mode, only the choices beside ongoing rolls appear, and the addon still saves History.

Open History from the game's AddOns settings even when the roll window is hidden. You can also enable **Show minimap button** in either settings panel. Left-click the minimap button for History or right-click for Options.

**Language** follows the game by default. Choose a language and font in Options or **Settings → AddOns → Loot Rolls Plus**. In Options, the lists open beside the window and grow when you resize it. Hover to preview and click to save. Star fonts to show them first the next time you open the font picker. Loot names and the game's own item text follow the client language.

[Antrakt Fonts](https://www.curseforge.com/wow/addons/antrakt-fonts) adds more font choices and can make languages such as Japanese available on clients without a matching font. The addon uses the game's fonts by default.

With a compatible version of Antrakt Fonts, **Shift-click Font** to search and compare shared fonts. A regular click still opens all compatible choices, including the game's fonts.

## Commands

| Command | Action |
| --- | --- |
| `/lrplus` | Hide the roll window or return to its selected display mode |
| `/lrplus show` | Restore the roll window in Always mode |
| `/lrplus history` | Open or close History |
| `/lrplus config` | Open or close Options |
| `/lrplus pos` | Reset the window position |
| `/lrplus days` | Show the history limit (365 days with rolls by default) |
| `/lrplus days N` | Set the account-wide limit (1–3650 days with rolls). Lowering it deletes older entries for this character immediately and for other characters when you log in to each one. |
| `/lrplus reset` | Ask for confirmation before clearing this character's history |
| `/lrplus demo party` | Preview party rolls |
| `/lrplus demo raid` | Preview a 40-player raid |
| `/lrplus demo off` | Close the preview |
| `/lrplus import` | Retry the history import |

## Credits

Based on [Loot Rolls Inspector](https://www.curseforge.com/wow/addons/loot-rolls-inspector) by Carlos (mr_mirror). [MIT license](LICENSE) · [Changelog](CHANGELOG.md).
