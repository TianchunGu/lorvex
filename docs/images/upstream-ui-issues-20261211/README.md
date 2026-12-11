# Mac UI issue comparisons (2026-12-11)

Sample-data screenshots for boyugou/lorvex issues #76 and #77. All images are
unmodified window captures from DEBUG previews backed by the real seeded
in-memory core, with EventKit and CloudKit disabled. No production database,
private tasks, or user calendar was opened.

- Before: upstream main at `c8f951c63196dfa778837dca957337abf24b175a`.
- Issue 76 after: that baseline plus the task-card selection/focus fix extracted
  from TianchunGu/lorvex#18. No toolbar or time-tracking changes.
- Issue 77 after: that baseline plus the toolbar boundary fix extracted from
  TianchunGu/lorvex#24 and adapted to the upstream Calendar workspace. Inspector
  width remains upstream's existing 300–380 pt range; the fork's proportional
  pane layout and time-tracking features are excluded.
- Both sides: 1320 × 820 pt content size, English/en_US, preview clock 10:15,
  the same seeded task/calendar content, light and dark appearances. The preview
  day follows its sample product timezone (America/Los_Angeles), so the displayed
  date may differ from the capture machine's civil date.
- Captured headlessly without activating the app. Native toolbar items therefore
  appear inactive/gray. This is not a disabled-control defect.

A local, capture-only DEBUG tour hook opened Calendar once to load its timeline,
returned to Today to select the featured card, then captured Calendar with the
inspector closed and open. The hook changed only tour navigation and screenshot
stop timing; it did not change layout or task interaction, and is excluded from
the upstream PRs.

## Reading the comparisons

For #76, compare the highlighted area around the sample task "Draft the team
offsite agenda", especially the Start button, action line, and card padding.
The after image uses one rounded selection surface around the whole card.

For #77, compare Calendar's toolbar with the inspector closed and open. The
after version explicitly budgets search width around the centered mode control
and trailing actions, and follows the live inspector divider. The standard-width
before frame does not by itself demonstrate every reported overlap/resize case;
window geometry and interaction tests cover the additional states. These images
show static layout, not continuous resizing, IME behavior, or VoiceOver.

`manifest.json` records the pixel dimensions and SHA-256 digest of each PNG.
The source PNGs are evidence assets for the public issue discussion, not release
artifacts or a replacement for the project's behavioral verification.
