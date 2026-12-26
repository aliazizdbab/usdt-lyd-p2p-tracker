class AppStrings {
  const AppStrings({required this.isArabic});

  final bool isArabic;

  String get appTitle =>
      isArabic ? 'أسعار بينانس P2P ليبيا' : 'Binance P2P Libya';
  String get pairSubtitle => isArabic ? 'تتبع USDT / LYD' : 'USDT / LYD Tracker';

  String get bestBuy => isArabic ? 'أفضل سعر شراء' : 'Best Buy Price';
  String get bestSell => isArabic ? 'أفضل سعر بيع' : 'Best Sell Price';
  String get avg5 => isArabic ? 'متوسط أفضل 5' : 'Top-5 Avg';
  String get bestLabel => isArabic ? 'أفضل سعر' : 'Best Price';
  String get spread => isArabic ? 'الفرق (السبريد)' : 'Spread';
  String get lastUpdated => isArabic ? 'آخر تحديث' : 'Last Updated';
  String get refreshNow => isArabic ? 'تحديث الآن' : 'Refresh Now';
  String get refreshing => isArabic ? 'جارٍ الجلب...' : 'Syncing...';
  String get liveBadge => isArabic ? 'تحديث تلقائي' : 'AUTO LIVE';
  String get lyd => isArabic ? 'د.ل' : 'LYD';
  String get libyaTime => isArabic ? 'توقيت ليبيا' : 'Libya Time';
  String get utcTime => isArabic ? 'UTC' : 'UTC';
  String nextSyncIn(String mmss) =>
      isArabic ? 'التحديث التالي خلال $mmss' : 'Next auto-sync in $mmss';
  String get syncingCloudBanner => isArabic
      ? 'جارٍ مزامنة الأسعار التاريخية والسعر المباشر تلقائياً...'
      : 'Syncing historical & live prices automatically...';
  String cloudSyncedNote(int count) => isArabic
      ? 'تمت مزامنة $count قراءة تاريخية تلقائياً'
      : 'Synced $count historical snapshots automatically';
  String get singlePointHint => isArabic
      ? 'التسجيل التلقائي يعمل 24/7 سحابياً وعلى جهازك — سيكتمل المنحنى تلقائياً مع القراءات القادمة.'
      : '24/7 cloud & device tracking is active — the trend line builds automatically.';

  String get buyChartTitle =>
      isArabic ? 'أسعار الشراء (USDT/LYD)' : 'USDT/LYD Buy Prices';
  String get buyChartSubtitle => isArabic
      ? 'أقل سعر معروض لشراء USDT'
      : 'Lowest advertised price to buy USDT';
  String get sellChartTitle =>
      isArabic ? 'أسعار البيع (USDT/LYD)' : 'USDT/LYD Sell Prices';
  String get sellChartSubtitle => isArabic
      ? 'أعلى سعر معروض لبيع USDT'
      : 'Highest advertised price to sell USDT';

  String get minLabel => isArabic ? 'الأدنى' : 'Min';
  String get maxLabel => isArabic ? 'الأعلى' : 'Max';
  String get avgLabel => isArabic ? 'المتوسط' : 'Avg';
  String get noDataYet => isArabic
      ? 'جارٍ جلب البيانات التاريخية...'
      : 'Fetching historical data...';
  String get fetchFirstHint => isArabic
      ? 'يتم الجلب تلقائياً من بينانس P2P والأرشيف السحابي.'
      : 'Syncing automatically from Binance P2P & cloud archive.';

  String get exportCsv => isArabic ? 'تصدير CSV' : 'Export CSV';
  String get noDataToExport =>
      isArabic ? 'لا توجد بيانات لتصديرها بعد.' : 'No data to export yet.';
  String get exportSuccess =>
      isArabic ? 'تم تجهيز ملف CSV للمشاركة' : 'CSV ready to share';

  String get recentHistory => isArabic ? 'آخر القراءات' : 'Recent Snapshots';
  String get colTime => isArabic ? 'الوقت' : 'Time';
  String get colBuy => isArabic ? 'شراء' : 'Buy';
  String get colSell => isArabic ? 'بيع' : 'Sell';
  String get colSpread => isArabic ? 'الفرق' : 'Spread';
  String get totalRecords => isArabic ? 'إجمالي السجلات' : 'Total Records';

  String get settings => isArabic ? 'الإعدادات' : 'Settings';
  String get refreshInterval =>
      isArabic ? 'فترة التحديث التلقائي' : 'Auto-Refresh Interval';
  String get intervalNote => isArabic
      ? 'يعمل التحديث الدقيق أثناء فتح التطبيق، بالإضافة إلى جامع سحابي 24/7 كل 10 دقائق ومزامنة خلفية للأندرويد.'
      : 'Exact interval runs while open, backed by a 24/7 10-minute cloud collector plus Android background sync.';
  String minutesLabel(int m) => isArabic ? '$m د' : '${m}m';
  String get filterOutliers =>
      isArabic ? 'تصفية الإعلانات المروجة والشاذة' : 'Filter Promoted & Outlier Ads';
  String get language => isArabic ? 'اللغة' : 'Language';
  String get autoUpdateSection =>
      isArabic ? 'التحديثات التلقائية (GitHub)' : 'Auto-Updates (GitHub)';
  String get autoCheckOnStartup =>
      isArabic ? 'فحص التحديثات تلقائياً عند التشغيل' : 'Check updates on startup';
  String get checkUpdateNow =>
      isArabic ? 'فحص التحديثات الآن' : 'Check for Updates';
  String get checkingUpdates =>
      isArabic ? 'جارٍ فحص التحديثات...' : 'Checking for updates...';
  String get upToDate => isArabic
      ? 'التطبيق محدّث إلى آخر إصدار'
      : 'You are on the latest version';
  String updateAvailable(String v) =>
      isArabic ? 'يتوفر تحديث جديد: v$v' : 'New update available: v$v';
  String get downloadUpdate =>
      isArabic ? 'تحميل وتثبيت التحديث' : 'Download & Install';
  String get later => isArabic ? 'لاحقاً' : 'Later';
  String get updateCheckFailed =>
      isArabic ? 'تعذر فحص التحديثات حالياً.' : 'Could not check for updates.';
  String get githubRepoLabel => isArabic ? 'مستودع GitHub' : 'GitHub Repository';

  String get clearData => isArabic ? 'مسح السجل التاريخي' : 'Clear History';
  String get clearConfirmTitle =>
      isArabic ? 'تأكيد مسح البيانات' : 'Confirm Clear Data';
  String get clearConfirmBody => isArabic
      ? 'هل تريد حذف جميع الأسعار المحفوظة محلياً؟ لا يمكن التراجع عن هذه العملية.'
      : 'Delete all locally saved price snapshots? This cannot be undone.';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get delete => isArabic ? 'حذف' : 'Delete';
  String get dataCleared =>
      isArabic ? 'تم مسح السجل التاريخي' : 'Historical data cleared';
  String get close => isArabic ? 'إغلاق' : 'Close';
  String get autoTimerLabel => isArabic ? 'تلقائي كل' : 'Auto every';

  // Chart view switcher & TradingView Pro
  String get chartModeClassic => isArabic ? 'كلاسيك' : 'Classic';
  String get chartModeTradingView => 'TradingView Pro';
  String get tvTitle =>
      isArabic ? 'شارت TradingView الاحترافي' : 'TradingView Pro Chart';
  String get tvSubtitle => isArabic
      ? 'تكبير وتصغير • شموع يابانية • متوسط EMA • سبريد'
      : 'Pinch zoom • Candlesticks • EMA • Spread';
  String get tvBoth => isArabic ? 'شراء + بيع' : 'Buy + Sell';
  String get tvBuy => isArabic ? 'شراء' : 'Buy';
  String get tvSell => isArabic ? 'بيع' : 'Sell';
  String get tvCandles => isArabic ? 'شموع' : 'Candles';
  String get tvArea => isArabic ? 'مساحة' : 'Area';
  String get tvEma => 'EMA';
  String get tvSpreadHist => isArabic ? 'السبريد' : 'Spread';
  String get tvFitZoom => isArabic ? 'ضبط الزوم' : 'Fit';
  String get tvFullscreen => isArabic ? 'ملء الشاشة' : 'Fullscreen';
  String get tvGestureHint => isArabic
      ? 'اسحب للتحريك • قرّب بإصبعين للتكبير • اضغط مطولاً للمؤشر'
      : 'Drag to pan • Pinch to zoom • Touch & hold for crosshair';
}
