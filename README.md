# ready

Check whether a capsule repo is ready for registry submission.

`ready <capsule-dir>` runs six paperwork checks (capsule.toml parses,
required fields, crush-pkg category, license, required files, git tag
`v<version>`) and prints a draft registry entry when they all pass.

Build in progress — see the pheobe task for the done condition.
