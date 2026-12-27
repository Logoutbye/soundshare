# SoundShare website

```sh
npm ci
npm run dev     # preview
npm run build   # static site in out/
```

## Deploy to Vercel

Import the GitHub repository. Select Next.js and set the project's Root Directory to `website`. Keep the default build and output settings so Next.js handles the static export.

The download buttons use the latest SoundShare GitHub release by default. Set these variables in Vercel or in `website/.env.local` to override the links.

| Variable | Value |
| --- | --- |
| `SOUNDSHARE_REPOSITORY_URL` | Optional public GitHub repository URL. It also supplies the base URL for both latest-release downloads. |
| `SOUNDSHARE_MAC_DOWNLOAD_URL` | Optional direct DMG URL that overrides the GitHub release asset. |
| `SOUNDSHARE_ANDROID_DOWNLOAD_URL` | Optional direct APK URL that overrides the GitHub release asset. |

The default asset filenames are `SoundShare-macOS-arm64.dmg` and `SoundShare-Android.apk`. The static build reads these settings at build time. Deploy again after changing a variable.
