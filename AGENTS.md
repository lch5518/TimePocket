# Time Pocket repository instructions

- This private monorepo is the canonical source for Time Pocket. Edit `mac/`, `mobile/`, `iphone-preview/`, and `docs/` here, not older workspace snapshots.
- Follow [CONTRIBUTING.md](CONTRIBUTING.md) for all commit messages and pull request titles: `type(scope): concise English imperative summary`. Use lowercase types and scopes; scopes are required (`mac`, `mobile`, `preview`, `docs`, `repo`).
- Keep commits focused on one logical change; include associated tests and documentation. Never rewrite existing history merely to normalize commit messages.
- Use `dev` for development and keep `main` stable. Branch features and fixes from `dev`, run the relevant platform tests before pushing, and maintain platform-specific version tags. Merge to `main` only for an intentional stable release.
- Use only the canonical GitHub repository `lch5518/TimePocket`. Never commit actual focus data, signing keys, credentials, compiled bundles, dependencies, or build caches. Preserve existing user data and previously installed apps until an intentional deployment.
