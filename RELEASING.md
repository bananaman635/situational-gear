# Sharing Situational Gear with the guild (WowUp)

Guildmates install once from a GitHub link in WowUp, and WowUp offers every new version
as an update. Publishing a version is one command: push a tag.

## One-time setup (you)

1. Create a **public** GitHub repository, for example `situational-gear`, empty (no README).
   WowUp can only reliably download from public repos. Private repos need every member to
   add a personal GitHub token in WowUp, and that path has known 403 errors
   (WowUp issue #1520). "Guild only" therefore means: only share the link in the guild.
   Anyone with the link could install it.
2. In this folder:

   ```
   git remote add origin https://github.com/<you>/situational-gear.git
   git push -u origin main
   ```

3. On GitHub: Settings → Actions → General → Workflow permissions → "Read and write
   permissions" (lets the release job create releases). No other secrets are needed.

## Publishing a version

1. Add a section to `CHANGELOG.md` (it becomes the release notes).
2. Commit, then tag and push:

   ```
   git tag v1.0.0
   git push origin main v1.0.0
   ```

GitHub Actions runs the smoke tests, then the BigWigs packager builds
`SituationalGear-v1.0.0-forever.zip` and attaches it to a GitHub Release. The version
shown in game comes from the tag. Tags containing `alpha` or `beta` are published as
pre-releases, which WowUp only offers to people on its Beta channel.

Every push to `main` also runs the tests (Actions tab, "Tests").

## What guildmates do (once)

1. Install WowUp (wowup.io), version 2.24.1 or newer. Older versions do not know WoW: Forever.
2. In WowUp's client picker choose **World of Warcraft: Forever**. If it is missing,
   Options → add the `Wow.exe` in the `_forever_` folder.
3. Get Addons → **Install from URL** → paste `https://github.com/<you>/situational-gear`
   → Install.
4. Updates then show up in My Addons like any other addon.

If they had a manual copy, delete `Interface/AddOns/SituationalGear` first so WowUp owns it.
