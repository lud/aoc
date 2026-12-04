_mix_deps:
  out=$(mix deps.get) && echo "all dependencies fetched" || { echo "$out"; exit 1; }

test:
  mix test

coverage:
  excuse check --run-coverage

credo:
  mix credo

dialyzer:
  mix dialyzer

format:
  mix format --migrate

readme:
  mix rdmx.update README.md

_libdev_check:
  mix libdev.check

_git_status:
  git status

release bump:
  #!/usr/bin/env bash
  set -euo pipefail
  notes=tmp/release-notes.md
  if [ -f "$notes" ]; then
    mix version --{{bump}} --confirm --annotation-file "$notes"
    mv "$notes" "tmp/release-notes.$(date +%Y%m%dT%H%M%S).md"
  else
    mix version --{{bump}} --confirm
  fi

push-release:
  #!/usr/bin/env bash
  set -euo pipefail
  git push --follow-tags
  tag=$(git describe --tags --abbrev=0)
  gh release create "$tag" --title "$tag" --notes "$(git cliff --latest --strip all)"

check: _mix_deps format readme _libdev_check _git_status
