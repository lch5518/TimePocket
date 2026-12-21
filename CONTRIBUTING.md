# Contributing to Time Pocket

Choose the smallest change that addresses the issue and test it on the affected platform. The [Mac](mac/README.md), [mobile](mobile/README.md) and [iPhone preview](iphone-preview/README.md) guides cover setup and known limitations.

## Report an issue

- For a bug, include the app version or commit, platform, OS, steps to reproduce, expected behavior and actual result.
- For timer problems, include the time zone, start and end times, pauses, overlapping intervals and the expected total. Use made-up data.
- For a feature, describe the task, the current friction and an observable success condition.
- Remove personal information from logs and screenshots. Keep private data and security-sensitive details out of issues and pull requests.

## Work on a change

Start from the latest `dev` and create a branch for your change. Use a descriptive name such as `feat/mac-daily-total` or `fix/mobile-input-border`.

```sh
git switch dev
git pull --ff-only origin dev
git switch -c fix/mobile-input-border
```

Keep changes focused. Include tests and documentation for the behavior you change. Preserve existing records and backup compatibility. Explain any migration, including how to prepare a backup before upgrading.

## Check your work

Run the relevant checks before pushing. Each row starts at the repository root. Node projects use Node.js 26 and npm 11. Install dependencies with `npm ci` in each relevant Node directory.

| Area | Checks |
| --- | --- |
| macOS | `cd mac && swift test && CONFIGURATION=release ./script/build_and_run.sh --package` |
| Mobile | `cd mobile && npm run typecheck && npm test`. Use `npm run export:mobile` to check both bundles. |
| Safari preview | `cd iphone-preview && npm run build`. Test on a trusted network with sample data. |
| Documentation | Check relative links, example commands, English copy and the rendered output of any changed PDF or HTML file. |

For interface changes, describe what you checked manually and identify the device, simulator or browser. Test both Mac languages when changing labels. For timing changes, cover pause and resume, midnight and relevant overlap cases.

Inspect `git diff --cached` and run `git diff --cached --check` before committing. Never commit real focus history, exported backups, local preview URLs or QR codes, credentials, signing keys, generated apps, dependencies or caches.

## Commit messages and pull request titles

Use Conventional Commits in the form `type(scope): summary`. Both the type and the required scope are lowercase. Use one space after the colon, an English imperative summary and no trailing period. Aim for 72 characters or fewer.

| Type | Use for |
| --- | --- |
| `feat` | A user-facing capability |
| `fix` | A correction to existing behavior |
| `refactor` | Internal restructuring with unchanged behavior |
| `perf` | Performance improvements |
| `style` | Formatting and whitespace. Use `feat` or `fix` for visible UI changes. |
| `docs` | Guides and documentation |
| `test` | Added or updated tests |
| `build` | Build configuration, dependencies and packaging |
| `ci` | Continuous integration and delivery workflows |
| `chore` | Tooling, release preparation and maintenance |
| `revert` | Reverting an earlier commit |

| Scope | Area |
| --- | --- |
| `mac` | macOS app in `mac/` |
| `mobile` | iOS and Android app in `mobile/` |
| `preview` | `iphone-preview/` and the phone launchers |
| `docs` | Product specifications and design artifacts in `docs/` |
| `repo` | Repository policies, root files or one change shared across components |

```text
feat(mac): add daily focus total to menu bar
fix(mobile): prevent text input border overflow
feat(mobile): support drag-and-drop project ordering
refactor(mac): simplify timer state transitions
test(mac): cover focus sessions across midnight
build(mac): update app icon packaging
docs(repo): define commit conventions
chore(mac): prepare release 1.1.3
```

Use one commit per logical change. Split unrelated platform work. When the title needs context, leave a blank line and explain the reason and impact. Mark a breaking change with `!` after the scope, as in `feat(mac)!: change the backup format`. Add a separate `BREAKING CHANGE:` footer describing affected data or settings and migration steps.

Apply the same title convention to pull requests and squash commits. Leave existing history intact.

## Submit and release

Push your branch with `git push -u origin HEAD` and open a pull request against `dev`. Summarize user-visible changes, test results and outstanding verification. Include sanitized screenshots for visual changes when useful.

Integrate tested work into `dev`. Promote it to `main` only for a deliberate stable release. Choose each platform's version separately using semantic versioning (major.minor.patch). Commit types do not automatically bump versions. Use platform-specific tags such as `mac-v1.2.0` and `mobile-v0.2.7`. Keep distributable builds in release assets.
