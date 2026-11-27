#!/usr/bin/env bash
# Licensed to the Apache Software Foundation (ASF) under one or more
# contributor license agreements.  See the NOTICE file distributed with
# this work for additional information regarding copyright ownership.
# The ASF licenses this file to You under the Apache License, Version 2.0
# (the "License"); you may not use this file except in compliance with
# the License.  You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

set -euo pipefail

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

[[ $# -eq 0 ]] || die 'Usage: publish-custom-release.sh'

for tool in git mvn xmllint perl; do
    command -v "$tool" >/dev/null || die "Required command not found: $tool"
done

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
root=$(pwd -P)
[[ -z $(git status --porcelain --untracked-files=no) ]] ||
    die 'Commit or stash tracked changes before publishing.'
source_commit=$(git rev-parse HEAD)
git var GIT_AUTHOR_IDENT >/dev/null
git var GIT_COMMITTER_IDENT >/dev/null

snapshot=$(git show "$source_commit:parent/pom.xml" |
    xmllint --xpath 'string(/*[local-name()="project"]/*[local-name()="version"])' -)
[[ $snapshot == ?*-SNAPSHOT ]] || die "Expected a -SNAPSHOT project version, found '$snapshot'."
version=${snapshot%SNAPSHOT}$(date +%Y%m%d)
git check-ref-format "refs/tags/$version" || die "Invalid release tag: $version"
if git show-ref --verify --quiet "refs/tags/$version"; then
    die "Release tag already exists: $version"
fi

mkdir -p target
release_dir=$(mktemp -d "$root/target/custom-release.XXXXXXXX")
worktree_added=false
cleanup() {
    if [[ $worktree_added == true ]]; then
        git -C "$root" worktree remove --force "$release_dir" ||
            printf 'Could not remove temporary worktree: %s\n' "$release_dir" >&2
    else
        rmdir "$release_dir"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

git worktree add --detach "$release_dir" "$source_commit"
worktree_added=true
cd -- "$release_dir"

printf 'Preparing %s from %s\n' "$version" "$snapshot"
poms=()
while IFS= read -r -d '' pom; do
    poms+=("$pom")
done < <(git grep -l -z -F "<version>$snapshot</version>" -- pom.xml '*/pom.xml')
[[ ${#poms[@]} -gt 0 ]] || die "No tracked POMs contain version $snapshot."
OLD_VERSION="$snapshot" NEW_VERSION="$version" perl -pi -e \
    's{<version>\Q$ENV{OLD_VERSION}\E</version>}{<version>$ENV{NEW_VERSION}</version>}g' -- "${poms[@]}"
git add -- "${poms[@]}"

mvn -B -ntp -Prepsy-release clean verify
git diff --quiet || die 'The build changed tracked files; refusing to tag the release.'
git commit -m "Release custom PDFBox $version"
git tag -a -m "Custom PDFBox $version" -- "$version"

if ! mvn -B -ntp -Prepsy-release clean deploy; then
    die "Deployment failed. Local tag $version was retained; check Repsy for a partial upload before retrying."
fi
printf 'Published %s to Repsy. Git tag %s is local; no Git refs were pushed.\n' "$version" "$version"