# Zoox Stats

An iOS app for exploring Zoox ride history with trip details, maps, statistics, and a shareable ride recap.

## Build from source

Use an Xcode version that supports the project's `.xcproj` format. From the repository root, create the local configuration file before opening the project.

```sh
cp -n ZooxSecrets.swift.example 'zoox stats/Core/ZooxSecrets.swift'
open 'zoox stats.xcodeproj'
```

The blank configuration leaves Zoox sign-in disabled. Live sign-in requires a local Firebase configuration. Git ignores the local configuration file.

Run the core test suite with `TZ=UTC swift test` after creating the configuration file.
