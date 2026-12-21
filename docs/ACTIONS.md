# GitHub Actions

## Build and Release

Workflow: `.github/workflows/build-release.yml`

It builds every variant with `scripts/build-all.sh`, writes release notes, and uploads the split `.7z` volumes.

### Triggers

1. **Push a tag to publish a release** (recommended)

   ```sh
   git tag v1.0.0
   git push origin v1.0.0
   ```

   Tags containing `-rc` or `-beta` are published as pre-releases.

2. **Run manually:** Actions → Build and Release → Run workflow. This builds artifacts only, without a release. Set `variant` to `X35H`, `X35S` or `VORTEX` to build just that one.

### Artifacts from manual builds

`upload-artifact` packages the files into **ZIP archives** before uploading them to Actions. Each upload step represents **one** artifact entry. This is normal GitHub behavior and does not mean that the split volumes failed.

After downloading the artifact ZIP and extracting it, you will see the `.7z.001`, `.7z.002`, etc. split volumes.

| Artifact name | Contents |
| --- | --- |
| `darkos-x35h-7z` | All X35H split volumes |
| `darkos-x35s-7z` | All X35S split volumes |
| `darkos-vortex-7z` | All VORTEX split volumes |
| `release-notes` | Release notes |

Artifacts are kept for **one day**. Tagged GitHub Release assets are permanent.

If you want each split volume **listed individually** for download, create a GitHub Release by pushing a tag (each attachment must be < 2 GiB).

### Base release configuration

| Variable | Default value | Description |
| --- | --- | --- |
| `DARKOS_RELEASE` | `v11172026` | RK2023 base for the X35H / X35S. Set in `config.env`; used for downloads and release notes |
| `LLJ503_RELEASE` | `20261211` | llj503 dArkOS4RK3562 base for the Vortex F5. Set in `config.env` |

## Check X35 kernel assets

Workflow: `.github/workflows/check-kernel-assets.yml`

Runs `scripts/verify-kernel-assets.sh` on pushes to `main` that touch the kernel, DTBs, modules, firmware, overlays, scripts or `config.env`, and can be run manually. It checks that the kernel assets install correctly for the X35H and X35S.
