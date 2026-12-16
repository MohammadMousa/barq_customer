# barq_customer

The Barq customer app (Flutter, Android): the customer proposes a price for a ride or a parcel, nearby drivers send
offers, and the customer picks one. Part of [Barq](https://github.com/MohammadMousa/barq), a ride-hailing and parcel
delivery marketplace where drivers compete on price.

| New request | Offers | Driver assigned |
|---|---|---|
| ![New ride request with a proposed price](docs/screenshots/05_new_ride_price.png) | ![Offers from nearby drivers](docs/screenshots/01_offers.png) | ![Driver assigned](docs/screenshots/02_driver_assigned.png) |

| History | Notifications |
|---|---|
| ![Trip history](docs/screenshots/08_history.png) | ![Notifications](docs/screenshots/09_notifications.png) |

Screenshots use fictional people and phone numbers; map labels follow the map provider.

## Features

- Sign in with a code from the Telegram bot.
- Ride and parcel requests: pick the places (address search or the map), propose a price.
- Live offers with driver, vehicle and rating; choose one, then follow the driver on the map.
- Start code, trip progress, cash or online payment (Stripe, MyFatoorah), rating.
- History, in-app notifications, profile. English and Arabic (right to left).

## Run

Needs the [`barq`](https://github.com/MohammadMousa/barq) backend running and
[`barq_shared`](https://github.com/MohammadMousa/barq_shared) in the folder next to this one (the app depends on it by
path, so keep the folders side by side):

```
git/
  barq/  barq_shared/  barq_customer/  barq_driver/  barq_admin/
```

```bash
flutter pub get
flutter run                      # Android emulator, backend on this machine
flutter run --dart-define=BARQ_API_URL=http://<this machine's LAN address>:8083   # real phone
```

Plain HTTP is allowed in debug builds only; a release needs an HTTPS address.

## Test

```bash
flutter test && flutter analyze
```

Related: [barq](https://github.com/MohammadMousa/barq) (backend and docs),
[barq_driver](https://github.com/MohammadMousa/barq_driver),
[barq_admin](https://github.com/MohammadMousa/barq_admin).
