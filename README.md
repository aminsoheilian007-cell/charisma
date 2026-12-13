# عطرینو | فروش و انبار

نمونه برنامه Flutter برای فروشگاه عطر با رابط راست‌چین، فهرست نمونه محصولات، سبد خرید و ثبت فروش. با ثبت فروش، تعداد کالاها در SQLite کم می‌شود. روی Windows از SQLite FFI استفاده می‌شود و Android از افزونه بومی SQLite بهره می‌برد.

## بارگذاری در GitHub

1. یک مخزن جدید در GitHub بسازید و فایل‌های این پوشه را در ریشه مخزن بارگذاری کنید.
2. پس از push به شاخه `main` یا `master`، از تب **Actions** گردش‌کار **Build Flutter apps** را اجرا کنید. می‌توانید آن را هم‌زمان دستی با **Run workflow** آغاز کنید.
3. پس از اتمام، صفحه اجرای workflow را باز کنید و فایل‌های APK و Windows را از بخش **Artifacts** دانلود کنید.

## اجرای محلی

Flutter SDK و پشتیبانی پلتفرم مقصد را نصب کنید، سپس در پوشه پروژه اجرا کنید:

```sh
flutter pub get
flutter run
```

برای ساخت محلی، `flutter build apk --release` یا `flutter build windows --release` را اجرا کنید. برای Windows باید ابزارهای Visual Studio C++ و پشتیبانی Windows در Flutter نصب باشند.
