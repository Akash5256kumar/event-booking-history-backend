# SolutionBowl – Mobile App Icon Pack

Original SVG outline icons for the SolutionBowl Universal Booking Aggregator UI concept.

## Brand palette
- Brand Orange: #F58232
- Brand Grey: #898B8D
- Charcoal: #171717
- Background: #F7F8FA
- White: #FFFFFF

## Folder structure
- `icons/navigation/` – home, bookings, events, calendar, profile
- `icons/bookings/` – flight, hotel, train, bus, car, movie, ticket, restaurant
- `icons/events/` – concert, sports, conference, workshop, exhibition, music
- `icons/accounts/` – email, Gmail-style mail mark, Outlook-style mail mark, link
- `icons/status/` – confirmed, pending, cancelled, completed
- `icons/actions/` – search, filter, bell, location, clock, reminder, upload, download, arrows, heart, settings, share, close, plus, menu

## Usage
These are editable vector SVG assets. They can be used directly in Flutter with `flutter_svg`:

```dart
SvgPicture.asset(
  'assets/icons/navigation/home.svg',
  colorFilter: const ColorFilter.mode(
    Color(0xFFF58232),
    BlendMode.srcIn,
  ),
);
```

Copy the `icons/` folder into your Flutter project's `assets/icons/` directory and declare it in `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/icons/
```

## Naming convention
All filenames use lowercase kebab-case or simple lowercase names. Keep filenames unchanged to make asset references predictable.

## Notes
- Icons are supplied as SVG vectors, not raster screenshots.
- Gmail and Outlook marks in this pack are generic mail-provider visual placeholders, not official trademark artwork.
- The pack contains interface icons represented in the mockup direction; generated screen illustrations and photography are not included.
