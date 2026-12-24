# storage

Use this package when you need the raw element column under a container: typed slots over an allocation that you initialize, read and move out of yourself, with no ordering or growth policy of its own.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/storage", branch: "main")`
- `.product(name: "Storage", package: "storage")`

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
- `Storage.Contiguous.Error` (typealias)
- `Storage.Generational` (struct)
- `Storage.Headed` (struct)
- `Store.Contiguous.Protocol` (typealias)
- `Store.Generational.Protocol` (typealias)
- `__StorageContiguousError` (enum)
