# Finish an interrupted upgrade

Check `presentor --version` and the last lines of the upgrade. A network failure can leave the old version in place. A package resolution error may name a newer Flutter requirement. Check the project's SDK pin before changing any shared toolchain.

If setup reports a path outside the talks folder, inspect the path and its links in `.presentor/managed.json` before trying again. Only restore trusted files inside the folder.

Find files ending in `.presentor-new`. Compare each with its neighbour. Carry local changes into the new template, save the merged contents under the original name and remove only the resolved copy. For a binary or an unclear conflict, show both choices and ask which to keep.

Read the notes again for each skipped version. Work through every talk, record the first unresolved error in each and finish independent changes. Leave private files and existing edits intact.
