# storage

Use this package when you need the raw element column under a container: typed slots over an allocation that you initialize, read and move out of yourself, with no ordering or growth policy of its own.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/storage", branch: "main")`
- `.product(name: "Storage", package: "storage")`

Module `Storage` here has the same name as the one of supabase/supabase-swift; to use both, write:

`.product(name: "Storage", package: "supabase-swift", moduleAliases: ["Storage": "SupabaseStorage"])`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

## Products

- `Storage` (library)

## Traits

- `Generational`
- `Memory`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Storage

- `Storage` (struct)
- `Storage.Contiguous` (struct)
- `Storage.Contiguous.Capacity` (typealias)
- `Storage.Contiguous.Error` (typealias)
- `Storage.Generational` (struct)
- `Storage.Headed` (struct)
- `Store.Contiguous.Protocol` (typealias)
- `__StorageContiguousCapacity` (struct)
- `__StorageContiguousError` (enum)
