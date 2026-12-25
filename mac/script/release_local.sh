#!/usr/bin/env bash
# One-command local signed & notarized release for Time Pocket for Mac.
# Reuses package_dmg.sh and verify_dmg.sh so the local artifact matches CI exactly.
set -euo pipefail

caller_dir="$PWD"
script_dir=$(cd "$(dirname "$0")" && pwd)
mac_dir=$(cd "$script_dir/.." && pwd)
repo_dir=$(cd "$mac_dir/.." && pwd)
cd "$mac_dir"

fail() { echo "Time Pocket release: $*" >&2; exit 1; }
info() { echo "==> $*"; }

usage() {
  cat <<'EOF'
Usage: ./script/release_local.sh [mac-vX.Y.Z] [options]

Build, test, Developer ID sign, Apple notarize, verify, and publish a stable
Mac release locally without waiting on GitHub Actions macOS runner queues.

Arguments:
  mac-vX.Y.Z           Optional release tag. Defaults to mac-v<Info.plist version>.

Options:
  --promote            Push dev, fast-forward main from dev, push main, create
                       and push annotated tag mac-vX.Y.Z, then return to dev.
  --notes-file <path>  Markdown file for GitHub Release notes.
  --no-publish         Build, sign, notarize, and verify locally without
                       creating a GitHub Release.
  --skip-tests         Skip `swift test` (only when already verified).
  --allow-dirty        Allow uncommitted changes (only with --no-publish).
  --dry-run            Validate git state, version, Developer ID, notary
                       profile, and GitHub CLI auth without building or pushing.
  -h, --help           Show this help message.

Environment overrides:
  APPLE_TEAM_ID        Team ID used to auto-detect Developer ID (default: 2T7ZP3279A)
  DEVELOPER_ID         40-char SHA-1 signing identity (auto-detected if unset)
  NOTARY_PROFILE       xcrun notarytool keychain profile (default: TimePocket)
  GH_REPO              Target GitHub repository (default: lch5518/TimePocket)
  GH_TOKEN             GitHub token (auto-resolved from `gh auth token -u <owner>`)
EOF
}

tag=""
promote=false
publish=true
skip_tests=false
allow_dirty=false
dry_run=false
notes_file=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --promote) promote=true; shift ;;
    --no-publish) publish=false; shift ;;
    --skip-tests) skip_tests=true; shift ;;
    --allow-dirty) allow_dirty=true; shift ;;
    --dry-run) dry_run=true; shift ;;
    --notes-file)
      [[ $# -ge 2 ]] || fail "--notes-file requires a path."
      notes_file="$2"
      shift 2
      ;;
    -h|--help) usage; exit 0 ;;
    -*) fail "Unknown option: $1 (run with --help)" ;;
    *)
      [[ -z "$tag" ]] || fail "Unexpected extra argument: $1"
      tag="$1"
      shift
      ;;
  esac
done

[[ "$(uname -m)" == arm64 ]] || fail "Run this release script on an Apple Silicon Mac."

actual_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
if [[ -z "$tag" ]]; then
  tag="mac-v${actual_version}"
fi

pattern='^mac-v([0-9]+\.[0-9]+\.[0-9]+)$'
[[ "$tag" =~ $pattern ]] || fail "Expected stable tag mac-vX.Y.Z (got: $tag)."
version="${BASH_REMATCH[1]}"
[[ "$version" == "$actual_version" ]] || fail "Tag version $version does not match Resources/Info.plist ($actual_version)."

if [[ "$allow_dirty" == true && ( "$publish" == true || "$promote" == true ) ]]; then
  fail "--allow-dirty can only be used with --no-publish (without --promote)."
fi

if [[ -n "$notes_file" ]]; then
  if [[ "$notes_file" != /* ]]; then
    notes_file="$caller_dir/$notes_file"
  fi
  [[ -f "$notes_file" ]] || fail "Release notes file not found: $notes_file"
  notes_file=$(cd "$(dirname "$notes_file")" && printf '%s/%s' "$PWD" "$(basename "$notes_file")")
fi

# 1. Git state checks
if [[ "$allow_dirty" == false ]]; then
  dirty=$(git -C "$repo_dir" status --porcelain)
  [[ -z "$dirty" ]] || fail "Working tree has uncommitted changes. Commit or stash first."
fi

current_branch=$(git -C "$repo_dir" symbolic-ref --short HEAD 2>/dev/null || echo "")

if [[ "$promote" == true ]]; then
  [[ "$current_branch" == dev ]] || fail "--promote must be run from the dev branch (current: ${current_branch:-detached})."
  if git -C "$repo_dir" rev-parse --verify --quiet "refs/tags/$tag" >/dev/null; then
    fail "Tag $tag already exists locally. Remove --promote to release the existing tag."
  fi
  if git -C "$repo_dir" ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
    fail "Tag $tag already exists on origin."
  fi
elif [[ "$publish" == true ]]; then
  git -C "$repo_dir" rev-parse --verify --quiet "refs/tags/$tag" >/dev/null \
    || fail "Tag $tag does not exist locally. Push/tag first or run with --promote."
  tag_commit=$(git -C "$repo_dir" rev-list -n 1 "refs/tags/$tag")
  head_commit=$(git -C "$repo_dir" rev-parse HEAD)
  [[ "$tag_commit" == "$head_commit" ]] \
    || fail "HEAD ($head_commit) does not match tag $tag ($tag_commit)."
  git -C "$repo_dir" ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1 \
    || fail "Tag $tag is not pushed to origin yet."
  git -C "$repo_dir" merge-base --is-ancestor "$tag_commit" origin/main \
    || fail "Tag $tag is not an ancestor of origin/main."
fi

# 2. Signing identity & Apple notarization profile checks
team_id="${APPLE_TEAM_ID:-2T7ZP3279A}"
notary_profile="${NOTARY_PROFILE:-TimePocket}"

if [[ -z "${DEVELOPER_ID:-}" ]]; then
  matches=$(security find-identity -v -p codesigning |
    awk -v team="($team_id)" '/"Developer ID Application:/ && index($0, team) {print $2}')
  match_count=$(printf '%s\n' "$matches" | awk 'NF {c++} END {print c+0}')
  [[ "$match_count" == 1 ]] || fail "Expected 1 Developer ID Application identity for team $team_id (found $match_count). Set DEVELOPER_ID explicitly."
  DEVELOPER_ID=$(printf '%s\n' "$matches" | awk 'NF {print; exit}')
fi
[[ "$DEVELOPER_ID" =~ ^[[:xdigit:]]{40}$ ]] || fail "DEVELOPER_ID must be a 40-character hex fingerprint."

xcrun notarytool history --keychain-profile "$notary_profile" >/dev/null 2>&1 \
  || fail "Notary keychain profile '$notary_profile' failed validation. Check xcrun notarytool store-credentials."

# 3. GitHub CLI auth & release collision check
gh_repo="${GH_REPO:-lch5518/TimePocket}"
gh_owner="${gh_repo%%/*}"
gh_token_override=""

run_gh() {
  if [[ -n "$gh_token_override" ]]; then
    GH_TOKEN="$gh_token_override" gh "$@"
  else
    gh "$@"
  fi
}

if [[ "$publish" == true ]]; then
  command -v gh >/dev/null 2>&1 || fail "GitHub CLI (gh) is required to publish releases."
  if [[ -z "${GH_TOKEN:-}" ]]; then
    if token=$(gh auth token -u "$gh_owner" 2>/dev/null) && [[ -n "$token" ]]; then
      gh_token_override="$token"
    fi
  fi
  run_gh api "repos/$gh_repo" --jq '.full_name' >/dev/null 2>&1 \
    || fail "Cannot access $gh_repo with gh CLI. Authenticate as $gh_owner or set GH_TOKEN."
  if run_gh release view "$tag" --repo "$gh_repo" >/dev/null 2>&1; then
    fail "GitHub Release $tag already exists on $gh_repo. Use --no-publish for a local rebuild."
  fi
fi

info "Release plan"
echo "  Tag:            $tag (version $version)"
echo "  Branch:         ${current_branch:-detached}"
echo "  Promote git:    $promote"
echo "  Publish GitHub: $publish ($gh_repo)"
echo "  Developer ID:   $DEVELOPER_ID (team $team_id)"
echo "  Notary profile: $notary_profile"
if [[ -n "$notes_file" ]]; then
  echo "  Notes file:     $notes_file"
fi

if [[ "$dry_run" == true ]]; then
  info "Dry run passed. Nothing was modified, built, or published."
  exit 0
fi

# 4. Run unit tests before any git promotion or packaging
if [[ "$skip_tests" == false ]]; then
  info "Running Mac unit tests (swift test)..."
  swift test
fi

# 5. Optional git promotion (dev -> main + annotated tag)
if [[ "$promote" == true ]]; then
  info "Promoting dev -> main and pushing tag $tag..."
  git -C "$repo_dir" push origin dev
  git -C "$repo_dir" switch main
  if ! git -C "$repo_dir" merge --ff-only dev; then
    git -C "$repo_dir" switch dev
    fail "Could not fast-forward main from dev."
  fi
  git -C "$repo_dir" push origin main
  git -C "$repo_dir" tag -a "$tag" -m "Time Pocket for Mac $version"
  git -C "$repo_dir" push origin "refs/tags/$tag"
  git -C "$repo_dir" switch dev
fi

# 6. Prepare DMG layout tools, package, sign, notarize, and verify
if [[ ! -x .cache/dmg-tools/bin/python ]]; then
  info "Installing DMG layout tools..."
  ./script/dmg/setup.sh
fi

info "Building, signing, notarizing, and packaging $tag..."
DEVELOPER_ID="$DEVELOPER_ID" NOTARY_PROFILE="$notary_profile" ./script/package_dmg.sh "$tag"

info "Verifying mounted DMG, Finder layout, codesign, and Gatekeeper..."
./script/verify_dmg.sh "$tag"

dmg="dist/TimePocket-${version}-arm64.dmg"
sha="dist/TimePocket-${version}-arm64.dmg.sha256"
[[ -f "$dmg" && -f "$sha" ]] || fail "Expected release artifacts missing in mac/dist/."

if [[ "$publish" == false ]]; then
  info "Local release build complete (not published):"
  echo "  DMG:    $mac_dir/$dmg"
  echo "  SHA256: $(cat "$sha")"
  exit 0
fi

# 7. Publish to GitHub Releases
info "Publishing GitHub Release $tag to $gh_repo..."
release_args=(
  release create "$tag"
  --repo "$gh_repo"
  --verify-tag
  --latest
  --title "Time Pocket for Mac $version"
)
if [[ -n "$notes_file" ]]; then
  release_args+=(--notes-file "$notes_file")
else
  default_notes="Apple Silicon · macOS 14 or later. Quit Time Pocket, open the DMG and drag Time Pocket into Applications. Back up your records before upgrading. Existing 1.4.0+ users can update with one click from Settings → General → Software Update."
  release_args+=(--notes "$default_notes")
fi
release_args+=("$dmg" "$sha")

release_url=$(run_gh "${release_args[@]}")

info "Published $tag successfully!"
echo "  URL:    $release_url"
echo "  SHA256: $(cat "$sha")"
