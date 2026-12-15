# Architecture

Decision records: [ADR-0002](../adr/0002-technology-stack.md), [ADR-0003](../adr/0003-feature-first-structure.md).

> **Status:** **Implemented** for the foundation: theme, shared components, configuration, API client, session, router, and sign-in with profile as the worked example. Copy `lib/features/auth` and `lib/features/profile` when building a feature.

## The flow of one screen

```mermaid
flowchart LR
    W[Widget<br/>ui/] --> N[Notifier<br/>state/]
    N --> R[Repository<br/>data/]
    R --> C[ApiClient<br/>core/api]
    C --> S[(VIRAMO API)]
```

| Layer | Folder | Does | Must not |
|---|---|---|---|
| Widget | `features/<f>/ui` | Draws state, sends user actions to the notifier | Call a repository, `dio` or storage; hold business state |
| Notifier | `features/<f>/state` | Holds the screen's state, calls repositories, turns failures into state | Import Flutter widgets or use `BuildContext` |
| Repository | `features/<f>/data` | One method per API call; maps JSON to models | Hold state; know about widgets |
| API client | `core/api` | HTTP, token, headers, envelope, error mapping | Know about any feature |

## Folders

| Folder | Contents |
|---|---|
| `lib/app` | The root widget, the router, the route names and access policy (`Routes.redirect`), the customer shell |
| `lib/core/api` | `ApiClient`, `ApiException`, error codes, pagination, idempotency keys |
| `lib/core/auth` | Token storage, and the event that says the API refused the token. The session itself (`SessionController`) is in `features/auth/state`, because it holds the `User` model and `core` imports no feature |
| `lib/core/providers.dart` | The providers every feature shares: configuration, token store, API client, clock |
| `lib/core/config` | `AppConfig` |
| `lib/core/money` | The money type and its formatting |
| `lib/core/state` | State logic shared by features: the cursor-paged list |
| `lib/core/payment` | The checkout interface and its Cashfree and Razorpay implementations |
| `lib/core/platform` | Small platform channels of our own, such as screen-capture protection (`SecureScreen`), and opening a web page in the phone's browser (`ExternalLinkOpener`, the only user of `url_launcher`) |
| `lib/core/time` | Facility time: showing and choosing times on the facility's clock |
| `lib/core/theme` | Colour, typography, spacing and radius tokens; the `ThemeData` |
| `lib/core/widgets` | Components used by more than one feature |
| `lib/features/<f>/data` | The repository |
| `lib/features/<f>/data/models` | Request and response models and their enums, one type per file. See [data-model.md](../architecture/data-model.md) |
| `lib/features/<f>/state` | Notifiers and their state classes |
| `lib/features/<f>/ui` | Screens and the widgets only this feature uses |
| `lib/l10n` | ARB files |

## Import rules

| From | May import |
|---|---|
| `core/*` | Other `core/*`, packages. Never a feature. |
| `features/a/ui` | `features/a/state`, models from any feature's `data/models`, `core/*` |
| `features/a/state` | `features/a/data`, `core/*`, and another feature's **state** when it genuinely needs it (for example the session) |
| `features/a/data` | `core/*`, and **another feature's `data/models`** |
| `app/` | Everything; it is where features are wired together |

A feature never imports another feature's repository or `ui`. Models are the exception: they are plain data, so any feature may import another's `data/models` (the owner area shows `Booking`; a booking needs `BookingMode`). If two features need the same widget or logic, it moves to `core`. Navigation to another feature goes through a route name, not an import of its screen.

Imports inside `lib` are package imports (`package:app/...`), never relative. The Dart package is deliberately named `app`, not after the product, because the product's name may change.

## Naming

| Thing | Name | File |
|---|---|---|
| Screen | `BookingDetailsScreen` | `booking_details_screen.dart` |
| Notifier | `BookingDetailsNotifier` | `booking_details_notifier.dart` |
| Repository | `BookingRepository` | `booking_repository.dart` |
| Model | `Booking`, `Quote` | `booking.dart` |
| Provider | `bookingRepositoryProvider` | Beside what it provides |

One public class per file. A screen file contains the screen; its private sub-widgets may live in the same file until it passes about 200 lines.

## Roles

The customer and owner areas are two navigation shells under one router ([ADR-0001](../adr/0001-one-app-two-roles.md)). Everything owner-only lives in `features/owner`. The role decides what is shown; the API decides what is allowed.
