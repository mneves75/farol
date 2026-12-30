#!/bin/sh
set -eu
cd "$(dirname "$0")/../site"

if [ "$#" -gt 1 ]; then exit 2; fi
case "${1---check}" in
  --check) ;;
  --candidate)
    head=$(git rev-parse HEAD)
    remote=$(git ls-remote --exit-code origin HEAD)
    changes=$(git status --porcelain)
    if [ "$head" != "${remote%%[[:space:]]*}" ] || [ -n "$changes" ]; then
      echo "Candidate requires a clean checkout of the published default branch tip." >&2
      exit 1
    fi
    echo "Candidate source $head"
    git ls-remote --exit-code origin refs/heads/gh-pages
    if [ -e node_modules ] || [ -e dist ]; then
      echo "Use a fresh checkout for --candidate. Existing dependencies and output have been left intact." >&2
      exit 1
    fi
    ;;
  *) echo "Usage: scripts/release.sh [--check|--candidate]" >&2; exit 2 ;;
esac

pin=$(cat ../.node-version)
runtime=$(node --version)
if [ "${runtime%%.*}" != "v${pin%%.*}" ]; then
  echo "Expected Node ${pin%%.*}.x, found $runtime" >&2
  exit 1
fi
export BROWSER_CHANNEL="${BROWSER_CHANNEL:-chrome}"
if [ "${1:-}" = --candidate ]; then
  npm ci --ignore-scripts
fi
if command -v agent-test-lock >/dev/null 2>&1; then
  agent-test-lock -- sh -ec 'npm run build && npm test'
else
  npm run build
  npm test
fi

node --input-type=module <<'JS'
import {execFileSync} from 'node:child_process';
import {readdirSync, readFileSync, writeFileSync} from 'node:fs';
const identity = JSON.parse(readFileSync('dist/version.json','utf8'));
const files = readdirSync('dist',{recursive:true}).filter(name=>name!=='en').sort();
const hashes = execFileSync('shasum',['-a','256',...files],{cwd:'dist',encoding:'utf8'});
const result = {...identity, hashes:hashes.trim().split('\n')};
writeFileSync('release.json',JSON.stringify(result,null,2)+'\n');
console.log(identity);
JS
echo "Prepared site/dist only. Nothing published."
echo "Before publication, run --candidate, retain the current gh-pages SHA, review the hashes and complete the security gate."
echo "With approval publish only site/dist contents to gh-pages in one commit, then run scripts/verify-live.sh."
echo "On gh-pages use git revert <publication-commit> for an approved rollback. Review and push the revert."
