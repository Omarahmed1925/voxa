# Factory dashboard: reusable design and setup

`playbook/dashboard.html` is a single static file with no build step and no dependencies. Drop it
into any project's `factory/` folder next to `board.json`, and it shows every job on that project's
line. Nothing in it is tied to one project: the name, the reviewer list and the job titles all come
from the files beside it.

## 1. Setup in a new project

1. Copy `playbook/dashboard.html` to `factory/dashboard.html`.
2. Serve the folder: `cd factory && python -m http.server 8000`, then open
   `http://127.0.0.1:8000/dashboard.html`. Opening it as `file://` doesn't work, because the page fetches files.
3. Optionally add `"project": "<Name>"` at the top of `board.json`. It shows in the header and the tab
   title, and is removed from the front of job titles.

## 2. Data contract (what the page reads)

| File | Used for |
|---|---|
| `board.json` | `project`, `lastUpdated`, `jobs[]`, `improvements[]`. Polled every 2 s; the page re-renders only when the text changes. |
| `jobs[].stage` | `spec`, `build`, `review`, `decide`, `retro`, `merged`, `needs-human`. |
| `jobs[].reviews` | `{ reviewer: PASS \| CHANGES \| pending \| skipped }`. The reviewer list on the diagram is the union of keys across all jobs, in a known order (code, security, database, performance, ux, ui, store-compliance), with any others after them. |
| `jobs[].round`, `history[]` | Rounds; `history[]` holds earlier rounds' verdicts. If it is missing, earlier verdicts are read from the first `VERDICT:` line of each `round-N/review-<x>.md`. |
| optional job fields | `title`, `release`, `design_foundation`, `merge`/`note` (`squash <sha>`), `visual_loop` (`PASS 90 …`), `ci`, `branch`, `stacked_on`, `direction`, `decision`. |
| `<job>/spec.md` | Job title when the board has none: the first `#` heading with a `Spec NNN:` prefix and the project name removed. |
| `<job>/{request,spec,build,decision,retro}.md` | Detail tabs, rendered by a small markdown subset that escapes HTML first. |
| `<job>/visual/iter-k.md`, `round-N/review-*.md` | Reviews tab, each block expandable, with its verdict. |
| `<job>/evidence/` | Gallery, from the directory listing that `http.server` serves. |
| `retro-log.md` | "Recent decisions": lines like `- 2026-12-15 012-x APPROVE rounds=1 — note`. |

## 3. Design

- **Subject:** an assembly line. The page answers "where is each feature right now, and what did
  the reviewers say?"
- **The one bold element:** a full-width SVG pipeline of the real agents:
  - request → spec writer → builder → visual check;
  - then a fan-out to one pill per reviewer, which fans back in to the approver;
  - then retro → main, plus a dashed rework loop from the approver back to the builder.
  
  Everything else on the page stays quiet.
- **Live jobs on the diagram:**
  - every job that isn't merged sits as a numbered token at its current station, labeled with its title;
  - in-progress tokens are blue and pulse slowly; a job waiting on you is amber at the approver;
  - for a job in review, each reviewer pill shows its live verdict: blue pulsing for in review, green
    for passed, red for changes asked, dashed for not needed.
- **Replay:** the button sends every merged job down the line in order:
  - each job splits into one dot per reviewer, colored by that reviewer's real verdict;
  - rounds with changes asked turn red and travel the rework loop;
  - the merged counter goes up and each row flashes as its job lands.
  
  On load, the latest job plays once, but only when nothing is in progress, so live state is never hidden.
- **Palette:** dark navy and graphite by default, with a light theme.
  - Base colors: floor `#111824`, panels `#161f2e`, lines `#2d3b53`, text `#eaf0f7`.
  - One signal color, amber `#f2b544`, means "needs attention or action".
  - Verdict colors: green `#5cc79c` passed, coral `#f07563` changes asked, blue `#84aaea` in progress or in review.
- **Type:**
  - Bahnschrift (a DIN-style face; falls back to DIN Alternate, Barlow, then system-ui) for headings and numbers;
  - Segoe UI Variable or system-ui for text;
  - mono only for commit hashes, branches and file names.
- **Atmosphere:** two soft radial glows and a faint 44 px blueprint grid, faded with a mask. Panels
  have a 1 px border, a top sheen and a deep soft shadow.
- **Layout:**
  - full width up to 2200 px, with side padding of `clamp(1rem, 3vw, 3.5rem)`;
  - order: hero (status headline, Replay), pipeline panel, KPI row, then a jobs list with a side
    column for recent decisions and improvements;
  - job details open in a centered sheet (min(1200px, 94vw) by 90vh, blurred scrim), never in a thin side drawer.
- **Jobs list:** one row per job:
  - number and title, a six-station track (spec, build, review, decide, retro, merged);
  - one small square per reviewer verdict, and the number of rounds;
  - tags for Release, Design foundation and Waiting on you; filters for All, In progress, Waiting on you and Shipped.
- **Copy:**
  - the hero headline is a plain status sentence ("12 features shipped. The line is clear.", "One job is
    waiting for your decision.");
  - sentence case, no all-caps labels;
  - empty and error states say what to do next (for example, how to serve the folder).
- **Motion:**
  - the only automatic motion is the opening replay and the count-up;
  - everything else answers a click (sheet open, tab change, replay);
  - `prefers-reduced-motion` turns all of it off, including the replay.
- **Accessibility:**
  - real buttons everywhere; tabs with `role="tab"` and arrow-key navigation; Esc closes the sheet; focus stays inside it;
  - visible amber focus ring; the SVG has an `aria-label` describing the pipeline;
  - all markdown is HTML-escaped before rendering.

## 4. Verify after changing it

Take real screenshots at 1920 px and 390 px, in dark and light:
- with everything merged;
- with mocked live jobs, injected through the browser console (one in build, one in review with mixed verdicts, one waiting on you);
- partway through a replay that includes a rework round;
- with the sheet open on the Overview, Reviews and Evidence tabs.

Don't commit the mock jobs to `board.json`.
