# Making a release

Releases are built on GitHub by the [Build workflow](../.github/workflows/build.yml). Pushing a tag `v<version>` runs the tests, builds the Windows, macOS and Linux archives, and makes a **draft** release with the three archives attached. You check the draft and publish it by hand.

## Checklist

1. **Set the version** (here `0.2.0`) in every place below. `tests/unit/test_release.gd` fails if any of them disagree.
   - `project.godot`: `config/version="0.2.0"`
   - `export_presets.cfg`, Windows preset: `application/file_version="0.2.0.0"` and `application/product_version="0.2.0.0"`
   - `export_presets.cfg`, macOS preset: `application/short_version="0.2.0"` and `application/version="0.2.0"`
2. **Write the release notes** in `CHANGELOG.md`, under a heading that is exactly `## 0.2.0`. Everything up to the next `## ` heading becomes the release text. The tag build fails if this section is missing or empty.
3. **Run the tests locally:** `tools/run_tests.sh`.
4. **Commit and push to `main`**, then wait for the Tests workflow to pass.
5. **Tag that commit and push the tag:**
   ```sh
   git tag v0.2.0
   git push origin v0.2.0
   ```
   The tag must be `v` plus the exact `config/version`. Otherwise the build stops at "Tag matches the project version".
6. **Wait for the run.** On the Actions page, open the Build run labelled `v0.2.0`. It has two jobs: **Windows, macOS and Linux**, then **Draft release**. Both must be green.
7. **Publish the draft.** On the Releases page, find **PixelForge 0.2.0**, which carries a *Draft* label. Check that **Assets** lists:
   - `PixelForge-0.2.0-windows.zip`
   - `PixelForge-0.2.0-macos.zip`
   - `PixelForge-0.2.0-linux-x86_64.tar.gz`

   Then click **Edit → Publish release**.

## Pitfalls

- **Run workflow (by hand) never makes a release.** A run started from the Actions page on `main` builds the archives and attaches them to the run, under **Artifacts** at the bottom of the run's page. It skips the release job, the tag check and the changelog check. Use it to try a build, not to release.
- **An entry with only "Source code (zip / tar.gz)" is the tag, not the release.** GitHub lists every tag on the Releases page. The draft is a separate entry, and you can only see it while signed in with push access. If it isn't there, the run is still going or has failed.
- **Every tag push makes a new draft.** Drafts don't claim the tag, so pushing the same tag again (for example after a failed run) adds a second "PixelForge 0.2.0" draft beside the first. Before you publish, keep one draft that has all three archives and delete the others.
- **Pushing a tag again** (after fixing a failed run) starts a fresh build. Delete the old drafts afterwards, as above:
  ```sh
  git push origin :refs/tags/v0.2.0   # delete the tag on GitHub
  git tag -f v0.2.0                   # move it to the fixed commit, if needed
  git push origin v0.2.0
  ```
- **Don't move a published release's tag.** Once a version is published, fix problems in a new version (`0.2.1`) instead.

## Building locally

```sh
GODOT_BIN=/path/to/godot tools/build_all.sh
```

This writes the same three archives to `build/release`. It needs Godot's export templates for the Godot version named in the workflow (`GODOT_VERSION`).
