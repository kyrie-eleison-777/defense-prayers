# defense-prayers
Deprecatory defense prayers against Christ enemies in the air or under ground

Site: https://kyrie-eleison-777.github.io/defense-prayers/

## Publishing

GitHub Actions (`.github/workflows/pages.yml`) deploys `site/` to GitHub Pages on every push to `main`.

```powershell
# First publish of a prayer (v1.0.0)
.\publish.ps1 -Source C:\path\priere.html -Slug saint-michel -Title "Prière à saint Michel" -Description "..."

# New version (default -Bump minor; also patch, major, or -Version 2.0.0)
.\publish.ps1 -Source C:\path\priere.html -Slug saint-michel -Bump patch

# Roll back: the prayer's address opens an earlier version again
.\set-latest.ps1 -Slug saint-michel -Version 1.0.0
```

`-Source` can be one `.html` file or a folder with `index.html` and its assets. Add `-NoPush` to commit locally without publishing.

## Layout

```
site/index.html                    home page, rebuilt from prayers.json
site/<slug>/latest/                copy of the latest version: the address to share, never changes
site/<slug>/                       same copy, so older shared links keep working
site/<slug>/v<x.y.z>/index.html    each published version, never overwritten
prayers.json                       titles, versions and which one is latest
```

Each publish is a commit plus a tag `<slug>-v<x.y.z>`.
