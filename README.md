# أسعار بينانس P2P ليبيا (USDT / LYD Tracker)

تطبيق أندرويد حديث لتتبع وتسجيل **أسعار Binance P2P** لزوج **USDT/LYD** (الدولار الرقمي مقابل الدينار الليبي) مع رسوم بيانية تفاعلية، تخزين محلي SQLite، دعم العربية والإنجليزية، وتحديثات تلقائية عبر GitHub Releases.

![App Icon](assets/icon/app_icon.png)

## المميزات الرئيسية

1. **جلب مباشر من Binance P2P بدون مفاتيح API**
   - يستخدم نقطة النهاية العامة `POST https://p2p.binance.com/bapi/c2c/v2/friendly/c2c/adv/search`
   - يجلب عروض **الشراء (BUY)** و **البيع (SELL)** بشكل منفصل.
   - يصفي الإعلانات المروجة والشاذة تلقائياً (قابل للتفعيل/التعطيل).
   - يحسب **أفضل سعر (Best Price)** و **متوسط أفضل 5 عروض (Top-5 Avg)**.
   - يتضمن إعادة المحاولة تلقائياً عند انقطاع الشبكة أو حدود الطلبات (Rate Limit).

2. **تخزين تاريخي محلي (SQLite - `p2p_history.db`)**
   - يحفظ كل قراءة مع الوقت بتوقيت **UTC** و **توقيت ليبيا (UTC+2)**.
   - يخزن `buy_best_price`, `buy_avg_price`, `sell_best_price`, `sell_avg_price`, `spread`, `spread_percent`.
   - تحديث تلقائي كل **5 دقائق** أثناء فتح التطبيق (قابل للتعديل من الإعدادات: 1، 2، 5، 10، 15، 30، 60 دقيقة) + مزامنة في الخلفية عبر Android WorkManager.

3. **واجهة داكنة أنيقة (Dark Mode) + عربي / إنجليزي**
   - بطاقات ملخصة: أفضل سعر شراء، أفضل سعر بيع، الفرق (بالدينار والنسبة)، آخر تحديث + زر **تحديث الآن**.
   - رسميان بيانيان تفاعليان منفصلان:
     - **أسعار الشراء (USDT/LYD Buy Prices)**
     - **أسعار البيع (USDT/LYD Sell Prices)**
   - فلاتر زمنية: `1H` / `24H` / `7D` / `30D` / `All` + التبديل بين **أفضل سعر** و **متوسط أفضل 5**.
   - جدول آخر القراءات وزر **تصدير CSV** للمشاركة أو فتحه في Excel.

4. **تحديثات تلقائية من GitHub Releases**
   - يفحص التطبيق تلقائياً آخر إصدار من `aliazizdbab/usdt-lyd-p2p-tracker` عند التشغيل (أو يدوياً من الإعدادات).
   - عند دفع وسم جديد مثل `v1.1.0` يقوم GitHub Actions ببناء APK جديد ونشره تلقائياً ليظهر داخل التطبيق.

## إصدار تحديث جديد تلقائياً

```bash
# عدّل رقم الإصدار في pubspec.yaml مثلاً إلى 1.0.1+2
git add pubspec.yaml
git commit -m "chore: bump version to 1.0.1"
git tag v1.0.1
git push origin main --tags
```

بعد اكتمال workflow في **GitHub Actions**، سيُنشر APK الجديد تلقائياً في **Releases** وسيظهر إشعار التحديث داخل التطبيق.

## البناء محلياً

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

ملف APK الناتج سيكون في:
`build/app/outputs/flutter-apk/app-release.apk`
