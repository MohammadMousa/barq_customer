# barq_customer

The Barq customer app (Flutter, Android): the customer proposes a price for a ride or a parcel, nearby drivers send
offers, and the customer picks one. Part of [Barq](https://github.com/MohammadMousa/barq), a ride-hailing and parcel
delivery marketplace where drivers compete on price.

[![Barq demo: a ride and a parcel from request to payment](https://img.youtube.com/vi/KdCxQNa-VtM/maxresdefault.jpg)](https://youtu.be/KdCxQNa-VtM)

Watch the demo of the whole Barq marketplace.

| New request | Offers | Parcel on the way |
|---|---|---|
| ![New ride request with a proposed price](docs/screenshots/05_new_ride_price.png) | ![Offers from nearby drivers](docs/screenshots/01_offers.png) | ![A parcel on its way, with the delivery code](docs/screenshots/02_parcel_on_the_way.png) |

| History | Notifications |
|---|---|
| ![Trip history](docs/screenshots/08_history.png) | ![Notifications](docs/screenshots/09_notifications.png) |

Screenshots use fictional people and phone numbers; map labels follow the map provider. They show the English interface;
the app is equally complete in Arabic (right to left).

## Features

- Sign in with a code from the Telegram bot.
- Ride and parcel requests: pick the places (address search or the map), propose a price, choose how to pay.
- Live offers with driver, vehicle and rating; choose one, then follow the driver on the map. While drivers are
  being found, rings pulse around the pickup point.
- Start code, trip progress, rating.
- Payment: cash or online, with the method chosen on the request (each shown with its icon). Online payments
  (Stripe, MyFatoorah) open a payment sheet inside the app, which closes by itself when the payment page is done;
  the trip counts as paid only when the server confirms it.
- Notifications: a bell with an unread count, and a message that slides in from the top when something new arrives
  while the app is open (offer received, driver arrived, payment received).
- History with places, status and payment method; profile.
- English and Arabic, switched from the menu or following the account; the layout flips right to left.
- Light and dark appearance: follows the phone, or set to light or dark from the menu (the map is darkened too).
- A distinct look: the bolt mark, Readex Pro and IBM Plex Sans Arabic bundled (so Arabic and Latin text look the same on
  every phone), soft rounded sheets with the map first, and spark yellow only for what is live.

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
