#!/usr/bin/env bash
# Builds the site and publishes it to Cloudflare Pages (project "potfolio").
# First time: npx wrangler login, then in the Cloudflare dashboard add the
# custom domain potfolio.xyz to the Pages project (Workers & Pages > potfolio > Custom domains).
#
# Usage:  bash scripts/deploy_cloudflare.sh
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT="${CF_PAGES_PROJECT:-potfolio}"

HOST=cloudflare bash scripts/build_site.sh

# Create the Pages project the first time (ignored if it already exists).
npx wrangler@3 pages project create "$PROJECT" --production-branch main >/dev/null 2>&1 || true
npx wrangler@3 pages deploy dist --project-name "$PROJECT" --branch main --commit-dirty=true
