#!/usr/bin/env bash
# Build Release, Developer ID + notarize, tag vX.Y.Z, GitHub release.
#
# Usage:
#   ./scripts/release.sh                 # full release (always notarized)
#   ./scripts/release.sh --dry-run       # notarized zip only, no tag/push/gh
#   ./scripts/release.sh --skip-build    # reuse existing Release .app, then notarize
#   ./scripts/release.sh --skip-notarize # emergency: zip without Apple notary
#   ./scripts/release.sh --skip-homebrew # publish, but do not update the Homebrew cask
#
# Requires: Developer ID in Keychain, notarytool profile GrokUsageBar-notary,
# xcodebuild, gh (except dry-run), clean git tree (except dry-run).
#
# After the GitHub release is published, the cask Casks/grokusagebar.rb in the
# local clone of the Homebrew tap (HOMEBREW_TAP_DIR, default
# ~/Developer/homebrew-tap) is updated to the new version and SHA256, committed
# and pushed to origin main. Problems updating the tap are warnings only: the
# release is already published. Skipped with --dry-run, --skip-notarize or
# --skip-homebrew.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="GrokUsageBar"
BUNDLE_ID="com.sergiocomeron.GrokUsageBar"
DERIVED="${ROOT}/build"
TEAM_ID="${DEVELOPMENT_TEAM:-6PUHQ5CYQS}"
DRY_RUN=0
SKIP_BUILD=0
SKIP_NOTARIZE=0
SKIP_HOMEBREW=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --skip-build) SKIP_BUILD=1 ;;
    --skip-notarize) SKIP_NOTARIZE=1 ;;
    --skip-homebrew) SKIP_HOMEBREW=1 ;;
    -h|--help)
      sed -n '2,22p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ -d /Applications/Xcode-beta.app ]]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-beta.app/Contents/Developer}"
elif [[ -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
fi

# MARKETING_VERSION from pbxproj (first match).
VERSION="$(
  grep -m1 'MARKETING_VERSION' "${ROOT}/${APP_NAME}.xcodeproj/project.pbxproj" \
    | sed -E 's/.*MARKETING_VERSION = ([^;]+);/\1/' \
    | tr -d ' '
)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not read MARKETING_VERSION from project.pbxproj" >&2
  exit 1
fi
TAG="v${VERSION}"
SRC="${DERIVED}/Build/Products/Release/${APP_NAME}.app"
DIST="${ROOT}/dist"
ZIP_NOTARIZED="${DIST}/${APP_NAME}-${VERSION}-macos-notarized.zip"
ZIP_PLAIN="${DIST}/${APP_NAME}-${VERSION}-macos.zip"

echo "→ Version ${VERSION}  tag ${TAG}"

if [[ "${DRY_RUN}" -eq 0 ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    echo "error: gh CLI required (brew install gh && gh auth login)" >&2
    exit 1
  fi
  if [[ -n "$(git -C "${ROOT}" status --porcelain)" ]]; then
    echo "error: working tree not clean. Commit first." >&2
    git -C "${ROOT}" status -sb
    exit 1
  fi
  if git -C "${ROOT}" rev-parse "${TAG}" >/dev/null 2>&1; then
    echo "error: tag ${TAG} already exists" >&2
    exit 1
  fi
fi

mkdir -p "${DIST}"

if [[ "${SKIP_NOTARIZE}" -eq 0 ]]; then
  echo "→ Notarizing (Developer ID + notarytool)…"
  if [[ "${SKIP_BUILD}" -eq 1 ]]; then
    "${ROOT}/scripts/notarize.sh" --skip-build
  else
    "${ROOT}/scripts/notarize.sh"
  fi
  ZIP="${ZIP_NOTARIZED}"
  SIGNING_LINE="Developer ID Application + notarized (team ${TEAM_ID})"
  INSTALL_GATEKEEPER="Open the app (Gatekeeper should accept it as notarized)."
else
  echo "warning: --skip-notarize set; zip will NOT be accepted by Gatekeeper on other Macs" >&2
  if [[ "${SKIP_BUILD}" -eq 0 ]]; then
    echo "→ Building Release (unsigned-for-distribution)…"
    xcodebuild \
      -project "${ROOT}/${APP_NAME}.xcodeproj" \
      -scheme "${APP_NAME}" \
      -configuration Release \
      -derivedDataPath "${DERIVED}" \
      -destination 'platform=macOS' \
      DEVELOPMENT_TEAM="${TEAM_ID}" \
      CODE_SIGN_STYLE=Automatic \
      build
  else
    echo "→ Skipping build (using existing ${SRC})"
  fi
  if [[ ! -d "${SRC}" ]]; then
    echo "error: missing ${SRC}" >&2
    exit 1
  fi
  rm -f "${ZIP_PLAIN}"
  ditto -c -k --sequesterRsrc --keepParent "${SRC}" "${ZIP_PLAIN}"
  ZIP="${ZIP_PLAIN}"
  SIGNING_LINE="Apple Development only (team ${TEAM_ID}) — not notarized"
  INSTALL_GATEKEEPER="Right-click → Open the first time (this build is not notarized)."
fi

if [[ ! -f "${ZIP}" ]]; then
  echo "error: missing zip ${ZIP}" >&2
  exit 1
fi

PREV_TAG="$(git -C "${ROOT}" describe --tags --abbrev=0 2>/dev/null || true)"
if [[ -n "${PREV_TAG}" ]]; then
  CHANGES="$(git -C "${ROOT}" log --no-merges --pretty=format:'- %s' "${PREV_TAG}..HEAD")"
else
  CHANGES="$(git -C "${ROOT}" log --no-merges -n 10 --pretty=format:'- %s')"
fi
if [[ -z "${CHANGES}" ]]; then
  CHANGES="- Release ${VERSION}"
fi

NOTES="${DIST}/release-notes-${VERSION}.md"
cat > "${NOTES}" <<EOF
## GrokUsageBar ${VERSION}

Menubar usage for Grok Build — same weekly limit as \`/usage\`.

### What's new
${CHANGES}

### Install
1. Download \`$(basename "${ZIP}")\`
2. Unzip → move \`${APP_NAME}.app\` to **Applications**
3. ${INSTALL_GATEKEEPER}
4. Ensure you are logged in with \`grok login\`

### Build
- Bundle ID: \`${BUNDLE_ID}\`
- ${SIGNING_LINE}
EOF

if [[ "${DRY_RUN}" -eq 1 ]]; then
  echo "→ Dry run complete."
  echo "  App:  ${SRC}"
  echo "  Zip:  ${ZIP}"
  echo "  Notes:${NOTES}"
  exit 0
fi

echo "→ Tagging ${TAG}"
git -C "${ROOT}" tag -a "${TAG}" -m "Release ${TAG}"
git -C "${ROOT}" push origin HEAD
git -C "${ROOT}" push origin "${TAG}"

echo "→ Creating GitHub release ${TAG}"
gh release create "${TAG}" \
  --title "GrokUsageBar ${VERSION}" \
  --notes-file "${NOTES}" \
  "${ZIP}"

echo ""
echo "Published: https://github.com/SergioComeron/GrokUsageBar/releases/tag/${TAG}"

# --- Homebrew tap (cask) -----------------------------------------------------
# Non-fatal on purpose: the GitHub release is already published at this point.
update_homebrew_cask() {
  local tap_dir="${HOMEBREW_TAP_DIR:-${HOME}/Developer/homebrew-tap}"
  local cask="${tap_dir}/Casks/grokusagebar.rb"
  local sha branch

  if [[ "${SKIP_NOTARIZE}" -eq 1 ]]; then
    echo "→ Homebrew: skipped (--skip-notarize; the cask points to the notarized zip)"
    return 0
  fi
  if [[ "${SKIP_HOMEBREW}" -eq 1 ]]; then
    echo "→ Homebrew: skipped (--skip-homebrew)"
    return 0
  fi
  if [[ ! -d "${tap_dir}/.git" || ! -f "${cask}" ]]; then
    echo "warning: Homebrew tap clone not found at ${tap_dir} (or missing Casks/grokusagebar.rb)." >&2
    echo "warning: cask NOT updated. Clone SergioComeron/homebrew-tap there or set HOMEBREW_TAP_DIR, then update version/sha256 by hand." >&2
    return 0
  fi

  sha="$(shasum -a 256 "${ZIP}" | awk '{print $1}')"
  if [[ ! "${sha}" =~ ^[0-9a-f]{64}$ ]]; then
    echo "warning: could not compute SHA256 of ${ZIP}; cask NOT updated." >&2
    return 0
  fi
  echo "→ Homebrew: updating cask in ${tap_dir} to ${VERSION} (${sha})"

  if [[ -n "$(git -C "${tap_dir}" status --porcelain)" ]]; then
    echo "warning: ${tap_dir} has uncommitted changes; cask NOT updated." >&2
    return 0
  fi
  branch="$(git -C "${tap_dir}" rev-parse --abbrev-ref HEAD)"
  if [[ "${branch}" != "main" ]]; then
    echo "warning: ${tap_dir} is on branch '${branch}', not main; cask NOT updated." >&2
    return 0
  fi
  if git -C "${tap_dir}" remote get-url origin >/dev/null 2>&1; then
    if ! git -C "${tap_dir}" pull --ff-only --quiet origin main; then
      echo "warning: git pull --ff-only failed in ${tap_dir}; cask NOT updated." >&2
      return 0
    fi
  else
    echo "warning: ${tap_dir} has no 'origin' remote; updating locally without pull/push." >&2
  fi

  # Only touch the top-level version and sha256 stanzas.
  if ! VERSION="${VERSION}" SHA="${sha}" perl -0pi -e '
      s/^(\s*version\s+")[^"]*(")/$1$ENV{VERSION}$2/m;
      s/^(\s*sha256\s+")[0-9a-fA-F]{64}(")/$1$ENV{SHA}$2/m;
    ' "${cask}"; then
    echo "warning: could not edit ${cask}; check it by hand." >&2
    return 0
  fi
  if ! grep -q "^  version \"${VERSION}\"$" "${cask}" || ! grep -q "^  sha256 \"${sha}\"$" "${cask}"; then
    echo "warning: ${cask} does not show version ${VERSION} / sha256 ${sha} after editing; restoring, update it by hand." >&2
    git -C "${tap_dir}" checkout -- Casks/grokusagebar.rb
    return 0
  fi
  if command -v ruby >/dev/null 2>&1 && ! ruby -c "${cask}" >/dev/null; then
    echo "warning: ruby -c failed on ${cask}; restoring." >&2
    git -C "${tap_dir}" checkout -- Casks/grokusagebar.rb
    return 0
  fi

  if [[ -z "$(git -C "${tap_dir}" status --porcelain -- Casks/grokusagebar.rb)" ]]; then
    echo "→ Homebrew: cask already at ${VERSION} with this SHA256; nothing to commit."
    return 0
  fi
  if ! git -C "${tap_dir}" commit -q -m "grokusagebar ${VERSION}" -- Casks/grokusagebar.rb; then
    echo "warning: commit failed in ${tap_dir}; cask updated locally but not committed." >&2
    return 0
  fi
  if git -C "${tap_dir}" remote get-url origin >/dev/null 2>&1; then
    if git -C "${tap_dir}" push -q origin main; then
      echo "→ Homebrew: pushed cask grokusagebar ${VERSION} to origin main."
    else
      echo "warning: git push failed in ${tap_dir}; commit is local, push it by hand." >&2
    fi
  fi
  return 0
}

update_homebrew_cask
