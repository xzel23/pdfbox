<!---
  Licensed to the Apache Software Foundation (ASF) under one or more
  contributor license agreements.  See the NOTICE file distributed with
  this work for additional information regarding copyright ownership.
  The ASF licenses this file to You under the Apache License, Version 2.0
  (the "License"); you may not use this file except in compliance with
  the License.  You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.
--->

# Release a custom PDFBox version to Repsy

This publishes the fork, not an official Apache PDFBox release. Run the
commands from the repository root on the branch you want to release. Use
JDK 11 or later, Maven 3.6.3 or later (`mvn -version`), Bash, Git, `xmllint`,
and Perl. Configure your Git author and committer identity before releasing.

## 1. Configure Repsy credentials

The `repsy-release` Maven profile targets `https://repo.repsy.io/mvn/dua3/dua3`.
Maven uses the credentials from the `dua3-repsy-repo` server entry in
`~/.m2/settings.xml`. If you already have that entry, reuse it; no environment
variables are needed unless the entry itself references them. Otherwise, add
an entry like this under `<servers>`, using a Repsy account with write access:

```xml
<server>
  <id>dua3-repsy-repo</id>
  <username>your-repsy-username</username>
  <password>your-maven-encrypted-password</password>
</server>
```

For CI, the server entry can reference environment variables such as
`${env.REPSY_USERNAME}` and `${env.REPSY_PASSWORD}` instead. Do not store
credentials in a POM or commit them to Git.

## 2. Publish the current revision

Commit the changes you want to release. The parent POM must have a version
ending in `-SNAPSHOT`. The script replaces `SNAPSHOT` with the current local
date (`YYYYMMDD`), for example `4.0.0-SNAPSHOT` becomes `4.0.0-20261127`.
There is only one release version per snapshot version per day. Before running,
check that this version is not already in Repsy, especially if releasing from
a different clone.

```sh
./publish-custom-release.sh
```

The script updates the version in the tracked POMs, including
`benchmark/pom.xml`, in a temporary detached Git worktree. The group ID
remains `org.apache.pdfbox`.
After `mvn -Prepsy-release clean verify` builds the reactor and passes its
tests, the script commits the version changes there and creates a local
annotated Git tag named exactly after the release version. It then runs
`mvn -Prepsy-release clean deploy`. The profile defers uploads until the
reactor succeeds. The `examples` module is built but is not deployed.

The script removes its temporary worktree and leaves your branch at its
snapshot version. It does not push any Git refs. To share the tag, run
`git push origin tag 4.0.0-20261127` after confirming the release, substituting
your tag and fork remote as needed.

Do not run `release:prepare`, `release:perform`, or enable `apache-release`
for this workflow; those are for Apache releases.

## 3. Confirm the release

In Repsy, check that the `pdfbox-parent` POM and the expected module artifacts
are present at the new version. From a separate consumer project, declare the
Repsy URL as a Maven repository with ID `dua3-repsy-repo`, then resolve
`org.apache.pdfbox:pdfbox:4.0.0-20261127` (substitute the version you
published). Use a fresh local Maven repository for this check so cached
artifacts cannot hide a missing upload.

If verification fails, no tag is created and nothing is uploaded. If deployment
fails, the local tag is retained; check Repsy for a partial upload before
retrying. If no artifacts were uploaded, you can retry `mvn -Prepsy-release
clean deploy` from a separate worktree checked out at the existing release tag.
Do not move the tag or reuse the version for different sources.