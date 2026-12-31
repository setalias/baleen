# Changelog

## Unreleased

### Changed
- Settings: the open page's icon in the menu is as bright as its name.
- Settings: the menu lists pages only. The sections of the open page are no longer repeated under its name.

## 0.6.0

### Changed
- The settings menu has a new layout, with page icons and each section in a box.
- Under What to filter, you can now turn off both choices, which turns chat filtering off.

### Fixed
- Menu rows no longer flicker under the mouse.

## 0.5.0

### Changed
- The settings menu and windows have a new look, in the style of the game's own: metal frame, worn brown panels, red buttons, and your other addons from this family as tabs down the right side. Prefer the old look? Click Menu look at the bottom of any settings page. It changes all of them at once.

## 0.4.3

- Fixed: the "Baleen tried to call the protected function Search" error after posting a group. Baleen no longer searches by itself at all. The Search again button is gone, and filter changes show on the game's next search (its Refresh button).
- The group finder's Filter panel has an X to close it and closes when you click anywhere outside it. "Show all" is now "Select all".

## 0.4.2

- Under What to filter, the hide choice now reads "Hide messages with these words", so both choices say "these words".

## 0.4.1

- Turning Group filtering off with its power button now also takes Baleen's Filter and Search again buttons off the Looking For Group window, so another group finder addon has it to itself.

## 0.4.0

- Fixed: the "Baleen tried to call the protected function Search" error after posting a group, once more. Search again no longer goes through the game's own group finder code, and Baleen no longer hooks the game's dropdowns.
- Group finder: hide players more than a few zones away from you (or on another continent), from the Filter button or settings.
- Group finder: hide groups whose note has one of your chat words (optional), and listings by players on your ignore list (on by default).
- Group finder: groups with a friend or guildmate go to the top.

## 0.3.2

- Adding a word under Words to show now switches to showing only those words, with a short note saying so. While that is on, the Words to hide section folds away.

## 0.3.1

- New players get a short welcome card on their first login: the words Baleen already hides, and an Edit words button that opens them.

## 0.3.0

- Group finder: hide listings by role. Players show when they signed up for a role you picked; groups show when they have an open spot for one.
- Group finder: hide listings by class and by level range (the player, or a group's leader), from the Filter button or settings.
- Group finder: hides groups whose note sells loot or runs (WTS, "75g") whatever playstyle they picked. On by default, "Hide sales in group notes".
- Group finder: a Search again button searches your last category and dungeons.
- Hide repeated messages now catches the same ad with different spacing.
- Guild recruitment catches more ads without a <Guild Name> tag ("guild" plus "looking for", "join", "guild tab" and the like).
- The Channels section lists the channels you hear this session and which row each one follows.
- Fixed: the "Baleen tried to call the protected function Search" error after posting a group. Baleen no longer fills in or posts from the game's listing tab and no longer touches its search dropdowns.

## 0.2.0

- The other addons' icons at the foot of the settings menu no longer run past its edge when you have many of them: they wrap into rows, with the version on its own line.
- Optional "Hide guild recruitment": ads with a <Guild Name> tag or two recruiting words.
- Optional "Trade talk only": in Trade, hide chatter with no item link, price or trade word.
- Each word can be an exact match or match any word that contains it ("lockpick" in "lockpicking").

## 0.1.0

First version.

- Hides Trade, General and other channel messages that carry words you pick, spaced spellings too.
- Hides group finder listings by playstyle, with a Filter button on the Looking For Group window.
- Remembers your last group search and your last listing.
- Optional: hide messages in all caps.
- Show only: flip the filter to see just messages with words you look for, without losing your hide list. Back to hiding at each login.
- Sales yells hidden too (Yell is on by default; Say stays off).
- Painted prism icon and banner.
- Settings window, minimap button, German, French and Spanish.
