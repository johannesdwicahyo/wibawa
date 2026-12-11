# 0.4.0: more views and bigger tables

Approved 2026-12-11. Built as five pull requests, then released as 0.4.0.

## Why

Wokku's tables will grow past what OFFSET paging and COUNT(*) handle well, and
competing admins (Avo) sell kanban and calendar views. The roadmap's M4 milestone
asks for both.

## Decided

1. **Large tables.** `index paging: :keyset` pages by "after id N" while the
   list is ordered by its primary key alone, and falls back to numbered pages
   for any other order. `index count: :estimate` asks PostgreSQL's planner
   (`EXPLAIN`) for a row estimate. Other databases count exactly. Skipping the
   count (`count: false`, `config.scope_counts = false`) already existed.
   MCP keeps offset paging.
2. **A view switcher, then kanban.** `kanban :status` (an enum or a select
   column). Search, filters, scopes and saved views apply to every view.
   Dragging a card is an update: same authorization, audit log and `refuse!`.
   Each card also has a "Move to" menu, so there is a keyboard path. A column
   shows at most 50 cards, then a link to the table filtered to it.
3. **Calendar.** `calendar :due_on`: a month grid with previous and next month,
   and a list by day on phones.
4. **Gallery.** `gallery :photo` (an attachment or a URL column): cards with the
   image, the title and a few fields, paged like the table.
5. **Map.** `map latitude:, longitude:`. The map script ships inside the gem.
   Tiles come from `config.map_tiles`, which the app sets. Without it the map
   view is off, so nothing reaches an outside service unless the app chose it.

## Not now

Week and day calendars, dragging on the calendar, kanban swimlanes. Each waits
for a user who asks.
