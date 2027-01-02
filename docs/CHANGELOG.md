# Changelog

`[~]` started, `[x] -> version, date` landed.

1. [~] 2026-12-29. Name: Ark. Companion to JW Library: one-tap import of
   backups from every device, merge, export back; plain JW-compatible notes
   plus OneNote-style rich notes; verse and publication links; reader;
   audio memos; encrypted; automatic sync between Ark devices; Android and
   Windows, iPhone later. Not on the site yet. (Docs, planner; no code yet.)
2. [~] 2026-12-29. Answers to the roadblocks: repo private; easiest path per
   device; protections around restore; an Ark layer riding on plain JW
   notes; explore the reader; proper conflict handling, deleted stays
   deleted; Cloudflare sync if well encrypted and reliable; native bookmarks;
   check JW Library's Jan 1 overhaul. (Planner updated.)
3. [~] 2026-12-29. A primary device holds the authority on what can't be
   merged, such as bookmarks and favourites. (Planner: "One primary device".)
4. [~] 2026-12-29. Repo stays public, code only. A deletion is recognised by
   comparing a device's backup with its own earlier one, by date. Three
   layouts to choose from. (Docs, planner, canvas; no code.)
5. [~] 2026-12-29. The Library: book map, chapter view, search; simple but
   pretty; light and dark. (0.2.0, made-up notes, on the working branch.)
6. [~] 2026-12-29. Encrypted storage; the logic of device-to-device sync; can
   Ark read the Bible and publications by itself? (0.3.0: vault, change log,
   `ark-relay` on Cloudflare; `docs/SYNC.md`, `docs/READER.md`.)
7. [~] 2026-12-29. A working first build for Android and Windows, with as much
   as can be done well. (0.3.0, built from the working branch: import, export,
   notes, tags, colours, pages, questions, bin, sync, lock, Bible text.)
8. [~] 2026-12-29. After trying 0.3.0: highlights on the words; publications
   streamed and kept; JW Library's purple but subtler, rounder; a design board
   with options; home screen; settings page; editor width, tags at the top;
   fewer popups; notes from a verse's number; colour and place in each note;
   richer pages. (0.4.0.)
9. [~] 2026-12-29. Formatting in JW Library notes too, plain underneath, and
   safe when the note is changed in JW Library. (0.4.0.)
10. [~] 2026-12-29. Design 1 (Lilac); bigger side bar buttons, more original
   accents; ten app icons to pick from; the note's colour behind its editor;
   every way of writing a scripture; links or bubbles; read or write; the
   floating verse box. (0.4.0; the icon waits for his pick.)
11. [~] 2026-12-30. App icon: more in the direction of the paper boat and the
   ark on the water; then the written sail's boat in the paper waves scene.
   Windows had the stock icon until now. (0.4.0.) "Perfect. Use that icon."
12. [~] 2026-12-30. Movement in tasteful places; highlights made in Ark, now
   that the counting of words proved right. (0.5.0.)
13. [x] 2026-12-30. After trying 0.5.0, a long list (0.6.0):
   - a. Verse box: drags 1:1, opens in the middle.
   - b. The new icon on Ark.exe.
   - c. Publications: no plus on every line; tap a line for a small plus. Notes
     on a highlighted span.
   - d. Boxes for letters that can't be drawn, in the note editor.
   - e. Editor's button bar above the title.
   - f. The place label: what it does; "pdos" and other unknown names.
   - g. Workbook and Watchtower: arrows to the week before and after.
   - h. Library: this week's outlined; noted publications in order; the top
     redone; categories, filters, sorting.
   - i. Full speed on desktop.
   - j. A note beside the text keeps its size when it's opened to edit, and the
     cursor lands where it was tapped.
   - k. Bible letters and app letters sized apart.
   - l. No rainbow in the top left corner.
   - m. Notes: kinds (pages, JW notes) look different from tags; all tags in a
     box to pick from.
   - n. Conflicts: empty gives way to what has words; two notes always both
     stay; a highlight is judged by seeing it in its place, one button a
     device; bookmarks there too.
   - o. Pages: sections with subsections, after Apple Notes.
   - p. Languages and translations, on the Bible screen and for the verse box.
   - q. Android: no scripture bubbles in a note; the "5" on Settings.
   - r. Security: how safe is it. Settings thought through five times; new
     looks and theme colours.
   - s. Every page at every size; nothing clipped or touching (Devices, name).
   - t. A polishing round, as the average user would meet it.
   - u. Saving shown while writing; "Saved... waiting for connection" offline.
   - v. Sticky notes: short, with ticks, among the pages.
   Found on the way: the icon was already on Ark.exe in build 10, Windows showed
   the old one from its cache; "pdos" is in no public list, so it's most likely
   a private file; the "5" counted open questions (gone); the desktop repainted
   all text on every frame.
14. [x] 2026-12-30. A Browse tab for what's in the database and had no place,
   with a box of numbers; a simple audio tab that records and takes files; the
   planner filled and brought up to date; what's still open from the outset
   (in STATE). "Push/make the files."
15. [x] 2026-12-30. Own private files, added by hand on each device, kept only
   there, never cleared to save space; their highlights and notes sync.
   EPUB, Word, text and web pages. PDF is still open.
16. [~] 2026-12-30. Sign the app with his own key. The build is ready for it; it
   needs his two secrets on GitHub (`docs/PIPELINE.md`).
17. [~] 2026-12-30. PDF and .jwpub as private files. (The restore test: fine at
   first look.) (0.7.0.)
18. [~] 2026-12-30. Six points (0.7.0): pictures, tables, pages in pages; changing
   bookmarks, a tag manager; a device added by QR; daily backups, history, undo;
   JW Library's folder on Windows read now and then, never taken in by itself,
   and what a desktop needs; Ark updates itself. And a skill: "brainstorm" on any
   Dingo product (`docs/method/brainstorm`), run on Ark the same day.
19. [x] 2026-12-30. "Bible" in the search was a filter, not a tag, and verses were
   only searched with it on. Now it's "Verses", and All finds them too. (0.7.0.)
20. [~] 2026-12-30. The button bar comes along when the page scrolls; 120 pictures a
   second on Android (needs his phone's number). (0.7.0.)
21. [~] 2026-12-30. "Scrolls" are called Studies, his pick; recordings in
   them; scriptures and references tappable everywhere; bubbles to drag. (0.7.0.)
22. [x] 2026-12-30. Everything checked in landscape and dark.
23. [~] 2026-12-30. His own signing key made; all three secrets are in.
24. [x] 2026-12-30. The QR code both ways, as the desktop has no camera. (0.7.0.)
25. [x] 2026-12-30. Windows as one .exe (an installer); pushed to `main`; Ark on
   dingodigital.app with download buttons to the latest release; the hub told
   about the brainstorm skill (its page is the hub's to make).
26. [x] 2026-12-30. A portable .zip for Windows next to the installer, with its
   own smaller link.
27. [x] 2026-12-30. The planner is the new version: Send wakes the Ark session, new
   tabs, Ark's look. Its data is untouched.
28. [~] 2026-12-30. What's typed in a publication's boxes goes to every device and
   shows in Ark, to change there. Two different answers are a question: this one,
   that one or both in the box; one button takes a device's for a whole article.
29. [~] 2026-12-30. The stutter after a tap or a deleted note: hidden pages wait
   until they're seen, and only what changed is worked out again.
30. [~] 2026-12-30. A .jwpub couldn't be added on the phone: Android gave it another
   ending. Now it can, and Ark is in the share menu for publications.
31. [~] 2026-12-30. A file to restore can go straight to the share menu, to JW
   Library, or be saved.
32. [~] 2026-12-30. Playlists go to every device, with their pictures and files, and
   into the file that's restored.
33. [~] 2026-12-30. "Verses" is gone from Notes: searching the Bible is the Bible
   tab's own search now. Searching everything still shows the first verses.
34. [x] -> 0.10.0, 2026-12-30. Stutters and lag while writing, and battery: a long note is no
   longer gone through for every letter, a save only draws what changed, syncing
   waits while he writes, the window's place isn't looked at every 4 seconds.
35. [x] -> 0.10.0, 2026-12-30. A note between the verses can go on with the whole window, also
   on a phone on its side. A button at the top hides or shows the notes; without
   them the text is in the middle.
36. [x] -> 0.10.0, 2026-12-30. Long notes are folded, with an arrow. Notes beside the text move
   down where they'd overlap; the text never has a gap.
37. [x] -> 0.10.0, 2026-12-30. Spelling (red) and a little grammar (blue), every English, words
   learned from the Bible and publications, his own dictionary, correcting by
   itself separately for each (off until he turns it on).
38. [x] -> 0.10.0, 2026-12-30. Scriptures are underlined while writing and open with a tap;
   "12v5", "12.5", "Dt" and two spaces count too.
39. [x] -> 0.10.0, 2026-12-30. Text and notes scroll as one; while a note beside the text is
   written each side scrolls by itself. No empty room under the text.
40. [x] -> 0.10.0, 2026-12-30. The references under a note fold and nothing is cut off; a line
   of room above; settings for the list and for a small Bible at each scripture.
41. [x] -> 0.10.0, 2026-12-30. "w11 4/15 pp. 20, 21" and the like open: older issues from
   their PDF, with the website as the way out.
42. [x] -> 0.10.0, 2026-12-30. The floating boxes hold the whole article or chapter, keep the
   place in colour, and their words can be copied. Boxes open on top of boxes.
43. [x] -> 0.10.0, 2026-12-30. Updates: no files left behind, a download that survives a bad
   connection, checked before it's installed; an arrow on Settings.
44. [x] -> 0.10.0, 2026-12-30. A note without highlighted words keeps its colour, also in the
   file for JW Library.
45. [x] -> 0.10.0, 2026-12-30. "Push it when you're done with everything and tested."
46. [x] 2026-12-30. "w91 12/15 pp. 8-13" didn't open. Ark now fetches the
   `.jwpub` itself where there's no EPUB (his decision), only its words. Files
   without any quotations opened as damaged; they open now, his own too.
47. [x] 2026-12-30. The highlighted words stood in a note twice, as the quotation
   and as the title. Shown once now; a title of his own stays with the quotation.
48. [x] 2026-12-30. A finer look with Apple's Notes in mind and a flavour of its own: rows
   in groups, signs in the sunset's colours, soft corners, buttons together on a
   slip, things that glide instead of jump, the boat where a page is empty.
   Small buttons on a coloured note take its colour. Nothing is drawn at rest
   (`test/rest_test.dart`).
49. [x] 2026-12-30. The format bar stands over the note only, in its colour. In it, and with
   Ctrl+K: a finder that links scriptures (with their words or without) and
   publications, by title, date, issue, page and paragraph, books and Insight.
50. [x] 2026-12-30. Ctrl+Right at the end of a text with several paragraphs went to the
   top of the page. It stays at the end.
51. [x] 2026-12-30. A note on a whole chapter wasn't at the chapter in JW Library. In
   Ark's file it's on the first verse now, also those restored before.
52. [x] 2026-12-30. Sticky notes: bullet points, and their references open, in the note and
   in the list. The phone's back button closes a floating box first.
53. [x] 2026-12-30. Sticky notes pinned to a place in a study, new or there already. A tap
   on the pin brings the note up, and the note says where it's pinned.
54. [x] 2026-12-30. A note written in is the same as the note read: letters, place, size,
   references. The cursor lands where it was tapped (`test/still_test.dart`).
55. [x] 2026-12-30. Phone: the keyboard moves the page with it, picture by picture; the top
   bar folds away, buttons stand above the keys; the page goes up while lines are added.
56. [x] 2026-12-30. Notes: Saved at the foot, rare things under three dots, X closes, whole
   screen from the Notes page too. The small Bible sign is gone; tap an underlined
   reference for "Open".
57. [x] 2026-12-30. References under notes stay folded or open everywhere, as last left.
58. [x] 2026-12-30. Settings regrouped: letters and size of notes, size of the boxes
   (75 to 200 %), buttons above or below. The box of a quote shows its article, with the
   quoted words marked.
59. [x] 2026-12-30. Versions: the third number goes up each time, the middle one only when an
   older Ark can't live with the newer. Ark holds to it: an older one leaves a newer
   file, backup or mailbox alone, waits, and asks for the update; what's written
   meanwhile goes across after. A part of a study it doesn't know stays in it.
60. [x] 2026-12-30. Settings: a search field as Android has, going to the setting and lighting it
   up; fewer things to look through (Safety holds backups, lock and key; Updates has its
   own line, and a newer Ark shows on top). It always opens on its first page.
61. [x] 2026-12-30. Chosen: the colour of new notes and sticky notes, the order of the formatting
   buttons, dark from sunset to sunrise, an evening light that grows slowly warmer, how
   long the screen stays on while reading or writing.
62. [x] 2026-12-30. An olive branch on Home's Bible button, for the rainbow.
63. [x] 2026-12-30. Playlists: pictures open large, one after the other; a video says so and
   opens on jw.org.
64. [x] -> 0.13.3, 2026-12-31. Search everywhere is forgiving (wrong spelling, other forms and words, any
   order, scriptures typed anyhow) and strict about what it shows. One page for
   notes, Bible and publications, together or apart; well-known stories and
   subjects go straight to their place.
65. [x] -> 0.13.3, 2026-12-31. Library: only what's used, still by kind. Publications nobody has a name
   for are only in Browse. A name Ark doesn't know is asked of jw.org.
66. [x] -> 0.13.3, 2026-12-31. Browse: ticked boxes aren't typed answers (kept, synced, restored as before);
   pictures in Files as thumbnails, large at a tap; other files can be saved.
67. [x] -> 0.13.3, 2026-12-31. Windows: an installer and updater window with the boat; a title bar of Ark's own.
68. [x] -> 0.13.3, 2026-12-31. Every press is heard: Take in is busy until the card goes, and what's
   written shows at once, before the disk has it.
69. [x] -> 0.13.3, 2026-12-31. Notes: going to the whole screen is one smooth movement; no scrolling far past
   the end; the colour behind a palette button; the New tag chip as wide as its words and
   staying on its line; "All tags" as the last suggestion, opening all of them.
70. [x] -> 0.13.3, 2026-12-31. A pen in a floating box beside "Open": a small floating note at that verse,
   then on with the note one was in. The one on hovering a scripture's bubble was tried and
   taken off again: the box is the only way (Luca).
71. [x] 2026-12-31 (0.13.4). The text in a floating box can be marked and noted like the page itself.
72. [x] 2026-12-31 (0.13.4). Studies: linking and bubbles are one window, with the rich search, put in as
   words or as a bubble. Bubbles, pictures and tables go anywhere and take any size,
   with the text flowing around them; nothing jumps by itself.
73. [x] -> 0.13.3, 2026-12-31. Studies: search among recordings; the sticky note search can't be clicked (bug);
   no study inside a study, a plain note instead.
74. [x] -> 0.13.3, 2026-12-31. Looks for a newer Ark at every start.
75. [x] -> 0.13.3, 2026-12-31. Phone: the mark in the bottom bar isn't behind its icon (screenshot).
76. [x] -> 0.13.3, 2026-12-31. Before the push: a right click (or holding, on Android) opens what can be done, on notes
   and studies in the lists and wherever else it helps; every menu, also the one for copying
   text, in Ark's own look.
77. [x] -> 0.13.3, 2026-12-31. Android: scrolling in the box of an older Watchtower is at 30 to 40 frames a
   second (bug): each greyed paragraph was a see-through layer on every frame.
78. [x] 2026-12-31 (0.13.4). Library: covers are fetched ahead, a few at a time, so there aren't rows of blank ones.
79. [x] 2026-12-31 (0.13.4). Windows: the mark in the side bar isn't behind its icon (screenshot).
80. [x] 2026-12-31 (0.13.4). A bookmark on one verse, from a tap or a right click on it.
81. [x] 2026-12-31 (0.13.4). The format bar glides to its new length after "+"; so do the tag suggestions,
   the bar over marked words and the steps of joining a device.
82. [x] (0.14.0) From the planner, 2026-12-31: Give the talk from Ark; Is everything safe?; Take everything out;
   What else have I written about this?; Print or share a page. "Show me before pushing."
83. [x] (0.14.0) Android: adding a photo to a study offers Photos or Camera.
84. [x] (0.14.0) "Link a Scripture in context menu while holding down text doesn't do anything."
85. [x] (0.14.0) On a tablet some boxes (such as the one to link a scripture) go under the navigation buttons.
86. [x] "reassigning a location to a note is a bit of a pain ... adding a publication is hard." Use the link window for
   it: publication, page, paragraph and the words in the paragraph the note goes to, word by word.
87. [x] The link window: the quoted words chosen word by word; the reference itself stays at the paragraph.
88. [x] "when viewing a note on my pixel on viewing mode, then tapping on a specific word to edit it, the cursor ends up
   somewhere other than where I tapped, and things kinda spaz out a little as the keyboard pops up."
89. [x] New skill, "deep dive": one goal, one long session, pass after pass until there's little left to find; helps to
   shape the goal; the hub is told. (`docs/method/deep-dive/SKILL.md`)
90. [ ] 2026-12-31. "how many steps required to get this on testflight?" Answered: three for him (four secrets, the app in App Store
   Connect, himself as tester), three for Ark (its native iPhone parts, a build on a Mac, a push).
91. [x] (0.14.0) "why is it that both times I imported into ark it said almost '6700 new', on both the pixel and tablet?"
   It counted what was new from that JW Library, places included. Now: what's new to Ark, notes and highlights by name.
92. [x] (0.14.0) "there is an issue with the highlighting registration. It seems to get off fairly quickly" (screenshot, bug):
   JW Library counts "1:6" as one word, Ark counted three. Highlights made in Ark after a reference are moved back onto their words.
93. [x] (0.14.0) "give me a way to now make sure that all my current and future highlights will in fact be in the right place":
   Settings, Safety, "Are highlights in place?" compares them with the titles JW Library gave their notes.
94. [x] 2026-12-31 (0.15.0). "new feature: daily reading": a plan (minutes, chapters or a date), today's part, mark it done,
   where the pace leads, a calendar with lit days.
95. [x] (0.15.0) "might be wise to wait a few seconds after typing has ceased to initiate sync": 8 seconds.
96. [x] (0.15.0) Links as a soft bubble; full screen grows from where the note sits; read and edit look exactly alike
   (his answers of 2026-12-31).
97. [x] (0.15.0) The deep dive, "improve the app in every way you can find". Sync: an hour of writing is one change, words are
   never put back, full disk, slow line, background. Speed: whole screen, saving, opening, search, long lists. Nothing cut off on
   a small phone; the way back is always there. Recordings can't land on one another; a deleted one goes on every device.
   A table isn't lost to Back; numbered lists count each depth; joining works after a failed try; an update can be stopped.
   What was found and why: `docs/STATE.md`.
98. [x] 2026-12-31 (0.15.1). "build the reading reminder and the midweek meeting plan. add notification support": a plan of its
   own kind, from the workbook, up to the evening of the meeting; "Remind me" under the daily reading, on each device.
99. [x] "new static item for all planners: suggested future deep dive": one slot, changed after each dive (the hub put it everywhere).
100. [ ] "Lets get an iPhone build going ... as smooth as possible, ask the hub for tips ... then let's get it on testflight":
   its native part, a try in a simulator with pictures, the parts signed as Apple wants (`docs/IPHONE.md`). TestFlight waits for the
   four secrets, the app in App Store Connect and "push".
101. [x] 2027-01-01 (0.15.1). "sometimes when i drag to highlight some text, hotkeys dont work" and "text formatting like bold or
   underline feels too sticky": dragging gives the editor the keyboard; the look of letters never comes from the line above;
   Copy with the right button leaves the words marked (`packages/flutter_quill/ARK.md`, `test/desk_write_test.dart`).
102. [x] 2027-01-01 (0.15.1). Six on notes: three bullets by depth; Backspace takes the bullet first; a back arrow from the whole
   screen to the half-size note, still being written; the cursor in a long note beside the text (it was off by as much as
   the text had waited at its end) and a smaller give when it's pressed; "Hide the notes" closes and saves; less room under the notes.
103. [x] 2027-01-01 (0.15.1). "The link a verse and publication feature is huge": read lately grouped by publication; examples from his own
   verses and a larger pool; old magazines open again (their own file names; no more 400); his own files are found and linked without
   their name leaving the device; boxes in articles come along whole; three taps take the whole line; "Link a reference".
104. [x] "when in view mode on a note, hide the format bar": it fades in and out, and the words stay where they are (`test/hidden_bar_test.dart`).
105. [x] "a few different ways to view the bible screen": straight to the text, page by page, or full screen; whole names of the books;
   colours on every chapter; both can be turned off (`lib/bible_looks.dart`).
106. [x] "Allow audio recordings to be specifically uploaded to the cloud": each one by itself, sealed, in a box apart from the notes';
   a device without the sound says calmly where it is (`lib/clouds.dart`, `docs/SYNC.md`). Clearing room waits for the Worker's update.
107. [x] "toast error every single time an edit was saved": two versions are said once, not at each save; JW Library's notice has an X
   and goes away.
108. [x] "It should bring me right to the paragraph with the quote on it": a remembered sentence is found in what Ark holds the words of and opens at its
   paragraph; "Look for this sentence in more" fetches more, by decade (`lib/reader/told.dart`, `lib/delve.dart`).
109. [x] "add ignore to spell check menu ... I want the spell check to win": Ignore (on this device), and only the spelling menu on a marked word.
   The place of a note ends in "…" and never shrinks.
110. [x] "polish the Give Talk feature": times as (6:45), (6 mins 45 secs), 6m45s and more; own times per point; goes on where it stopped; clock,
   page, lines, moving by itself, buzz, sides, keys (`lib/talk.dart`, `lib/times.dart`).
111. [x] 2027-01-01 (0.15.2). "do your suggested deep dive": years of use, and nothing lost or moved (`docs/STATE.md`, `docs/SYNC.md`).
112. [x] 2027-01-01 (0.15.2). "do another one on a topic you come up with": what Ark does and says when something goes wrong
   (`lib/wrong.dart`, `test/wrong_test.dart`, `test/full_disk_test.dart`).
113. [x] 2027-01-01 (0.15.3). A backup from the new JW Library: read, made and compared. Times written another way are no change; "Android" is asked about
   once (`test/january_test.dart`).
114. [x] 2027-01-01 (0.15.4). "deep dive: battery life and efficiency": any amount may be asked for, and it's done bit by bit; what was asked for is
   remembered and goes on by itself (`lib/reader/hands.dart`, NOTES "Battery", `test/modest_test.dart`, `test/idle_test.dart`, `test/sound_test.dart`, `test/many_pictures_test.dart`).
115. [x] -> 0.15.4, 2027-01-01. The link window: publications that wouldn't load (a second try by itself, "Try again", own files that were put away meanwhile,
   titles that led to issues there never were); editing a reference in place, from a right click or a long tap, with the steps up
   (article, issue, year, magazine, all; verse, chapter, book, Bible) and its words below without touching the link.
116. [x] -> 0.15.4, 2027-01-01. Tab puts in a real tab.
117. [x] -> 0.15.4, 2027-01-01. Part a, b or c of a verse, by a rule; not sure means all of it, and the letter stays in the name.
118. [x] -> 0.15.4, 2027-01-01. Every usual way of writing a reference to a publication, without false hits; Watchtowers whose pages run through the year.
119. [x] -> 0.15.4, 2027-01-01. The grey box in the link window no longer comes over the bar at the foot; a highlight that has a note says it with a pencil.
120. [x] -> 0.15.4, 2027-01-01. "look at googles recorder app … imitate": words while recording and for recordings that are there, voices, search, editing, cutting,
   favourites, sharing (`lib/recording.dart`, `lib/ears.dart`, `lib/said.dart`, `packages/sound_code`).
121. [x] -> 0.15.4, 2027-01-01. "allow an audio recording to be started from within a study … a popup window … that you can maximize": Record in a study's +, and the small window.
122. "work down the planner": [x] -> 0.15.4, 2027-01-01. read beside write (`lib/twin.dart`). "why is there two ways to access library": Ark's own bar leads each half, no second switch.
123. [x] -> 0.15.4, 2027-01-01. Catch a thought: share words, links and pictures to Ark, hold its icon, Ctrl+Alt+A on Windows; all in the Inbox (`lib/catching.dart`).
124. [x] -> 0.15.4, 2027-01-01. "a seamless way to be editing a note while being able to navigate elsewhere": Take it along, the editor in a small window over every page (`lib/along.dart`).
125. [x] -> 0.15.4, 2027-01-01. "add more animations… like the highlight being drawn": another colour flows over a highlight and one that's taken off is wiped away (`Strokes`), a tick is written (`Tick`), a bookmark drops in (`Drop`), a verse flies into the study beside or over the page (`lib/flight.dart`).
126. [x] -> 0.15.4, 2027-01-01. No Scripture bubble under + in the format bar: the link button does both (words or a bubble).
127. [x] -> 0.15.4, 2027-01-01. Sticky notes open to read: a reference opens, a tick ticks. A tap anywhere else starts the writing until it's closed. No switch (Luca: too busy).
128. [x] -> 0.15.4, 2027-01-01. A note or sticky note in a study has two looks: with everything in it (`NotePart`), or only a link (`Pin`); both in `lib/slips.dart`.
129. [x] -> 0.15.4, 2027-01-01. Planner `templates`: a new study starts from a pattern, and any study can be one (`lib/patterns.dart`).
130. [x] -> 0.15.4, 2027-01-01. Planner `recovery-sheet`: the recovery key as a page to print or save, with a code; a phone that joins, or lost its key, scans it (`lib/out/sheet.dart`).
131. [x] -> 0.15.4, 2027-01-01. Planner `look-up`: a line can be a question; all of them on Home and in one list, with their answers (`lib/asked.dart`).
132. [x] -> 0.15.4, 2027-01-01. Planner `meeting-prep`: a week's parts with their text, his notes and boxes, ticked when prepared; large letters at the meeting; first on Home on the day (`lib/prepare.dart`).
133. [x] -> 0.15.4, 2027-01-01. Planner `locked-folder`: one folder that asks for a finger each time, kept out of every list, search and Home, closed when it's left (`lib/shut.dart`).
134. [x] -> 0.15.4, 2027-01-01. Planner `restore-guard`: when a device's last backup is over an hour old, a new one is asked for before a file to restore is made. `own-files-names`: a shared note says "From a file of mine", never the file's name (my pick; Luca can still say otherwise).
135. [x] -> 0.15.5, 2027-01-02 (0.15.5). "bug on verse popout": the box of a verse with a letter (7a) was a grey block; where each verse's words begin was counted wrongly (`lib/verse_box.dart`). Every letter is now opened in `test/box_marks_test.dart`.
136. [x] -> 0.15.5, Right-clicking a reference shows only the normal menu, with "Open" first; "Edit the reference" is there and no longer with the left click (2027-01-02). 0.15.5.
137. [x] -> 0.15.5, A tap beside a window closes it on the first try, also when it has steps (the window to link). 0.15.5.
138. [x] -> 0.15.5, Android: back closed the page under a pop-up instead of the pop-up. The swipe asked every page there is (`lib/backing.dart`). 0.15.5.
139. [x] -> 0.15.5, A tick is drawn at once. It only played if it was kept within 250 ms, and reading waits 300. 0.15.5.
140. [~] "No userData.db found in any JW Library folder" on the PC: looks deeper, on another drive and beside Packages, and the test says what is there. Waits for what his PC says. 0.15.5.
141. [x] -> 0.15.5, Screenshot of a programme, "on Are highlights in place? page": highlights after a time of day were small bars. JW Library
   counts "10:00" as three words, Ark as one. All his highlights that can be opened fit now. The check no longer calls a
   title without the paragraph's number wrong, or one written by hand. 0.15.5.
142. [~] Deep dive from the planner, "From an outline to the platform, without a snag" (2027-01-02). On the working branch for 0.15.6, waits for "push".
   Giving: the same words stay in front (turning, letters, going on); a verse box as large and dark as the talk; nothing moves under a box, sheet or
   picture; Go on from Home in one tap; the large button goes on too; short points keep their time; Finish can be taken back; the last times can be
   seen again; recordings are put away while the times show; messages float above the clock; what isn't on the device is said before.
   Preparing: pasting from Word, Google Docs and PDFs keeps its shape; a file of his own becomes a study; points can be dragged, taken out and gone
   to; "Make a copy"; "(3 min. or less)". Meeting: numbers along the bottom, a question shows its paragraph. Printing: tall table rows and captions whole.
   Later rounds: the recording goes on after Finish and Go on; Android's back keeps the times like the cross; numbers of a pasted list stay what they
   were; a copy has its own sticky notes and inner studies; minutes at two levels count once; at the meeting his answers and notes show without the
   article too, and notes on the whole article; a point moved while words came from another device never writes over them; a tall picture fits in Word. A Word file made into a study keeps its numbers and steps; "a." and "b." stay lines of
   their own; a time set in the talk stays when its heading is reworded; numbered lists count on past dots under a number.
