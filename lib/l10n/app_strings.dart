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

  // Bottom navigation tabs
  String get tabMarket => isArabic ? 'السوق' : 'Market';
  String get tabWallet => isArabic ? 'محفظتي' : 'My Wallet';
  String get tabReports => isArabic ? 'التقارير والنسخ' : 'Backup & Reports';

  // Wallet strings
  String get walletTitle => isArabic ? 'محفظتي (USDT / LYD)' : 'My Wallet (USDT / LYD)';
  String get walletTotalInOut => isArabic ? 'إجمالي الداخل والخارج' : 'Total In & Out';
  String get walletCurrentHoldings => isArabic ? 'الموجود حالياً' : 'Current Holdings';
  String get netProfitLoss => isArabic ? 'صافي الربح / الخسارة' : 'Net Profit / Loss';
  String get unrealizedPnl => isArabic ? 'ربح/خسارة الرصيد الحالي' : 'Holdings P&L';
  String get realizedPnl => isArabic ? 'الربح المحقق' : 'Realized P&L';
  String get currentBalance => isArabic ? 'رصيد المحفظة' : 'USDT Balance';
  String get avgCost => isArabic ? 'متوسط التكلفة' : 'Avg Cost';
  String get marketValue => isArabic ? 'القيمة الحالية' : 'Market Value';
  String get totalIn => isArabic ? 'إجمالي الداخل' : 'Total In';
  String get totalOut => isArabic ? 'إجمالي الخارج' : 'Total Out';
  String get holdingCost => isArabic ? 'تكلفة الرصيد' : 'Holding Cost';
  String get addTransaction => isArabic ? 'إضافة معاملة' : 'Add Transaction';
  String get editTransaction => isArabic ? 'تعديل معاملة' : 'Edit Transaction';
  String get saveTransaction => isArabic ? 'حفظ المعاملة' : 'Save Transaction';
  String get txBuy => isArabic ? 'شراء' : 'Buy';
  String get txSell => isArabic ? 'بيع' : 'Sell';
  String get txDeposit => isArabic ? 'إيداع' : 'Deposit';
  String get txWithdraw => isArabic ? 'سحب' : 'Withdraw';
  String get txAll => isArabic ? 'الكل' : 'All';
  String get amountUsdt => isArabic ? 'الكمية (USDT)' : 'Amount (USDT)';
  String get unitPriceLyd => isArabic ? 'السعر للوحدة (د.ل)' : 'Unit Price (LYD)';
  String get useLivePrice => isArabic ? 'استخدام السعر المباشر' : 'Use Live Price';
  String get optionalFee => isArabic ? 'العمولة (اختياري)' : 'Fee (Optional)';
  String get noteOptional => isArabic ? 'ملاحظة (اختياري)' : 'Note (Optional)';
  String get dateAndTime => isArabic ? 'التاريخ والوقت' : 'Date & Time';
  String get totalPreview => isArabic ? 'الإجمالي بالدينار' : 'Total (LYD)';
  String get invalidAmount => isArabic ? 'أدخل كمية USDT صحيحة' : 'Enter a valid USDT amount';
  String get invalidPrice => isArabic ? 'أدخل سعراً صحيحاً بالدينار' : 'Enter a valid LYD price';
  String get noTransactionsYet => isArabic
      ? 'لا توجد معاملات في محفظتك بعد.'
      : 'No wallet transactions yet.';
  String get addFirstTxHint => isArabic
      ? 'اضغط "إضافة معاملة" لتسجيل أول عملية شراء أو بيع وحساب أرباحك تلقائياً.'
      : 'Tap "Add Transaction" to record your first trade and track P&L automatically.';
  String get deleteTxConfirmTitle => isArabic ? 'حذف المعاملة' : 'Delete Transaction';
  String get deleteTxConfirmBody => isArabic
      ? 'هل تريد حذف هذه المعاملة من محفظتك؟'
      : 'Delete this transaction from your wallet?';
  String get valuedAtSell => isArabic ? 'التقييم بسعر البيع المباشر' : 'Valued @ Best Sell';
  String get printWalletPdf => isArabic ? 'طباعة تقرير PDF' : 'Print PDF Report';

  // Backup & Reports strings
  String get googleBackupTitle =>
      isArabic ? 'النسخ الاحتياطي التلقائي (Google Drive)' : 'Google Drive Auto-Backup';
  String get googleBackupSubtitle => isArabic
      ? 'يحفظ محفظتك وسجل الأسعار تلقائياً في مجلد خاص وآمن داخل حسابك في قوقل.'
      : 'Automatically saves your wallet & price history privately in your Google account.';
  String get signInWithGoogle => isArabic ? 'تسجيل الدخول بحساب Google' : 'Sign in with Google';
  String get signOut => isArabic ? 'تسجيل الخروج' : 'Sign out';
  String get autoBackupToggle =>
      isArabic ? 'نسخ احتياطي تلقائي بعد كل تعديل' : 'Auto-backup after every change';
  String get backupNow => isArabic ? 'نسخ احتياطي الآن' : 'Backup Now';
  String get restoreFromDrive => isArabic ? 'استعادة من Google Drive' : 'Restore from Drive';
  String get lastBackupLabel => isArabic ? 'آخر نسخة احتياطية' : 'Last backup';
  String get neverBackedUp => isArabic ? 'لم يتم النسخ بعد' : 'Not backed up yet';
  String get backupSuccess =>
      isArabic ? 'تم حفظ النسخة الاحتياطية في Google Drive بنجاح' : 'Backup saved to Google Drive';
  String restoreSuccess(int txCount, int snapCount) => isArabic
      ? 'تمت الاستعادة: $txCount معاملة ودمج $snapCount سعر'
      : 'Restored $txCount transactions and merged $snapCount snapshots';
  String get localBackupTitle =>
      isArabic ? 'نسخة احتياطية محلية شاملة (ملف خاص)' : 'Local Full Backup (Private)';
  String get exportFullBackup => isArabic ? 'حفظ نسخة كاملة (JSON)' : 'Save Full Backup (JSON)';
  String get importFullBackup => isArabic ? 'استعادة نسخة كاملة' : 'Restore Full Backup';

  String get reportsTitle =>
      isArabic ? 'التقارير الاحترافية والطباعة (PDF)' : 'Professional PDF Reports';
  String get reportsSubtitle => isArabic
      ? 'تقرير شامل باللغتين مع شعار التطبيق وملخص الأرباح وسجل المعاملات وإحصائيات السوق.'
      : 'Branded bilingual report with logo, P&L summary, transactions table & market stats.';
  String get printPdf => isArabic ? 'طباعة التقرير (PDF)' : 'Print Report (PDF)';
  String get sharePdf => isArabic ? 'مشاركة / حفظ PDF' : 'Share / Save PDF';

  String get marketOnlyTitle =>
      isArabic ? 'مشاركة بيانات السوق فقط (بدون محفظتك)' : 'Market Data Only (No Wallet)';
  String get marketOnlyBadge =>
      isArabic ? 'آمن للمشاركة العامة' : 'Safe to share publicly';
  String get marketOnlySubtitle => isArabic
      ? 'صدّر أسعار السوق فقط لتشاركها مع مستخدم آخر كبيانات مرجعية دون أي بيانات شخصية أو معاملات.'
      : 'Export market prices only as reference data for other users without any wallet data.';
  String get exportMarketJson => isArabic ? 'تصدير بيانات السوق (JSON)' : 'Export Market (JSON)';
  String get exportMarketCsv => isArabic ? 'تصدير بيانات السوق (CSV)' : 'Export Market (CSV)';
  String get importMarketData => isArabic ? 'استيراد بيانات سوق مرجعية' : 'Import Market Data';
  String importMarketSuccess(int count) => isArabic
      ? 'تم دمج $count قراءة سوق جديدة بنجاح'
      : 'Merged $count new market snapshots';
  String get importMarketEmpty => isArabic
      ? 'لم يتم العثور على قراءات جديدة في الملف.'
      : 'No new market snapshots found in the file.';

  String get cloudArchiveTitle =>
      isArabic ? 'الأرشيف السحابي الدائم (كل دقيقة 24/7)' : '24/7 Cloud Archive (Every 1 Min)';
  String get cloudArchiveSubtitle => isArabic
      ? 'يتم جلب وحفظ الأسعار كل دقيقة على GitHub مجاناً حتى لو أغلقت هاتفك أو حذفت التطبيق.'
      : 'Prices are collected every minute on GitHub for free even if your phone is off or app is deleted.';
  String get syncFullArchiveNow =>
      isArabic ? 'مزامنة الأرشيف الكامل الآن' : 'Sync Full Cloud Archive';
  String get syncedMonthsLabel => isArabic ? 'الأشهر المؤرشفة' : 'Archived Months';

  // Google Sign-In OAuth helper
  String get googleSetupHelpBtn =>
      isArabic ? 'كيف أفعّل تسجيل الدخول بحساب Google؟' : 'How to enable Google Sign-In?';
  String get googleSetupTitle =>
      isArabic ? 'تفعيل ربط Google Drive' : 'Enable Google Drive Sign-In';
  String get googleSetupIntro => isArabic
      ? 'تسجيل الدخول بحساب Google يتطلب إضافة بصمة التطبيق مرة واحدة فقط في Google Cloud Console (دون الحاجة لإعادة بناء التطبيق). يمكنك استخدام النسخ الاحتياطي المحلي (JSON) فوراً حتى تفعل ذلك:'
      : 'Google Sign-In requires registering this app fingerprint once in Google Cloud Console (no rebuild needed). Local JSON backup works right now:';
  String get googleSetupStep1 => isArabic
      ? '1. افتح Google Cloud Console وأنشئ مشروعاً، ثم فعّل Google Drive API.'
      : '1. Open Google Cloud Console, create a project, and enable Google Drive API.';
  String get googleSetupStep2 => isArabic
      ? '2. من OAuth Consent Screen اختر External وأضف بريدك ضمن Test users.'
      : '2. In OAuth Consent Screen, pick External and add your email to Test users.';
  String get googleSetupStep3 => isArabic
      ? '3. من Credentials → Create OAuth Client ID → Android وأدخل القيم التالية:'
      : '3. In Credentials → Create OAuth Client ID → Android and enter:';
  String get openGoogleConsole =>
      isArabic ? 'فتح Google Cloud Console' : 'Open Google Cloud Console';
  String get copiedLabel => isArabic ? 'تم النسخ!' : 'Copied!';
  String get pkgNameLabel => isArabic ? 'اسم الحزمة (Package Name)' : 'Package Name';
  String get sha1Label => isArabic ? 'بصمة SHA-1 الدائمة' : 'Permanent SHA-1';

  // Alerts strings
  String get alertsTitle => isArabic ? 'التنبيهات الذكية' : 'Smart Alerts';
  String get activeAlertsTab => isArabic ? 'التنبيهات' : 'Alerts';
  String get alertHistoryTab => isArabic ? 'السجل' : 'History';
  String get addAlert => isArabic ? 'إضافة تنبيه' : 'Add Alert';
  String get editAlert => isArabic ? 'تعديل تنبيه' : 'Edit Alert';
  String get saveAlert => isArabic ? 'حفظ التنبيه' : 'Save Alert';
  String get fastMonitorTitle =>
      isArabic ? 'مراقبة فورية كل دقيقة' : 'Fast 1-Min Live Monitor';
  String get fastMonitorSub => isArabic
      ? 'إشعار صغير صامت يعرض السعر المباشر ويفحص التنبيهات كل 60 ثانية حتى والشاشة مغلقة.'
      : 'Small silent notification showing live prices and checking alerts every 60s even with screen off.';
  String get quietHoursTitle =>
      isArabic ? 'ساعات الهدوء الليلية (توقيت ليبيا)' : 'Quiet Hours (Libya Time)';
  String get quietHoursSub => isArabic
      ? 'إيقاف صوت الإشعارات مؤقتاً مع حفظ التنبيه في السجل.'
      : 'Silence notification sounds while still logging triggered alerts.';
  String get quietFrom => isArabic ? 'من' : 'From';
  String get quietTo => isArabic ? 'إلى' : 'To';
  String get testNotificationBtn =>
      isArabic ? 'اختبار الإشعار الآن' : 'Test Notification';
  String get testNotificationSent =>
      isArabic ? 'تم إرسال إشعار اختباري' : 'Test notification sent';
  String get alertCatPrice => isArabic ? 'السعر المستهدف' : 'Price Target';
  String get alertCatVolatility => isArabic ? 'تغيّر مفاجئ' : 'Market Move';
  String get alertCatSpread => isArabic ? 'السبريد' : 'Spread';
  String get alertCatWallet => isArabic ? 'محفظتي' : 'My Wallet';
  String get alertCondAbove => isArabic ? 'أعلى من أو يساوي (≥)' : 'At or above (≥)';
  String get alertCondBelow => isArabic ? 'أقل من أو يساوي (≤)' : 'At or below (≤)';
  String get alertCondMoveUp => isArabic ? 'صعود مفاجئ (+)' : 'Jump up (+)';
  String get alertCondMoveDown => isArabic ? 'هبوط مفاجئ (-)' : 'Drop down (-)';
  String get alertCondMoveAny => isArabic ? 'أي حركة (±)' : 'Any move (±)';
  String get alertRepeatOnce => isArabic ? 'مرة واحدة' : 'Once';
  String get alertRepeatRepeat => isArabic ? 'متكرر' : 'Repeat';
  String get alertCooldown => isArabic ? 'فترة التهدئة' : 'Cooldown';
  String get alertWindow => isArabic ? 'النافذة الزمنية' : 'Time Window';
  String get alertUnit => isArabic ? 'الوحدة' : 'Unit';
  String get alertThreshold => isArabic ? 'القيمة المستهدفة' : 'Target Value';
  String get alertMetric => isArabic ? 'المؤشر' : 'Metric';
  String get noAlertsYet => isArabic
      ? 'لا توجد تنبيهات مضافة بعد.'
      : 'No alert rules configured yet.';
  String get addFirstAlertHint => isArabic
      ? 'اضغط "إضافة تنبيه" لمراقبة السعر أو التغيّر المفاجئ أو أرباح محفظتك تلقائياً.'
      : 'Tap "Add Alert" to track target prices, sudden moves, spread, or wallet P&L.';
  String get noAlertEventsYet => isArabic
      ? 'لم يتم تفعيل أي تنبيه بعد.'
      : 'No triggered alerts recorded yet.';
  String get silencedBadge => isArabic ? 'صامت (هدوء ليلي)' : 'Silenced (Quiet Hours)';
  String get clearAlertHistory => isArabic ? 'مسح السجل' : 'Clear History';
  String get invalidThreshold =>
      isArabic ? 'أدخل قيمة صحيحة' : 'Enter a valid numeric value';
  String get deleteAlertConfirmTitle => isArabic ? 'حذف التنبيه' : 'Delete Alert';
  String get deleteAlertConfirmBody => isArabic
      ? 'هل تريد حذف قاعدة التنبيه هذه؟'
      : 'Delete this alert rule?';

  // Planner & Calculator tab
  String get tabPlanner => isArabic ? 'التخطيط' : 'Planner';
  String get tabReportsShort => isArabic ? 'النسخ' : 'Backup';
  String get plannerTitle =>
      isArabic ? 'الحاسبة والتخطيط المالي' : 'Calculator & Planner';
  String get planTitleHint =>
      isArabic ? 'اسم الخطة (مثال: خطة ديسمبر)' : 'Plan title (e.g. Dec DCA)';
  String get savedPlansBtn => isArabic ? 'خططي المحفوظة' : 'Saved Plans';
  String get savePlanBtn => isArabic ? 'حفظ الخطة' : 'Save Plan';
  String get planSavedMsg =>
      isArabic ? 'تم حفظ الخطة بنجاح' : 'Plan saved successfully';
  String get noSavedPlans =>
      isArabic ? 'لا توجد خطط محفوظة بعد.' : 'No saved plans yet.';
  String get planLoadedMsg => isArabic ? 'تم تحميل الخطة' : 'Plan loaded';
  String get convertToAlertsBtn =>
      isArabic ? 'تحويل لتنبيهات' : 'Create Alerts';
  String alertsCreatedMsg(int n) => isArabic
      ? 'تم إنشاء $n تنبيهات سعرية نشطة تلقائياً!'
      : 'Created $n active price alerts!';

  String get sourceAutoWallet =>
      isArabic ? 'تلقائي (محفظتي)' : 'Auto (My Wallet)';
  String get sourceManualExternal =>
      isArabic ? 'يدوي (محفظة خارجية)' : 'Manual (External)';
  String get existingUsdtLabel => isArabic ? 'رصيد USDT الحالي' : 'Existing USDT';
  String get existingAvgLabel =>
      isArabic ? 'متوسط التكلفة الحالي (د.ل)' : 'Current Avg Cost (LYD)';
  String get existingInLabel =>
      isArabic ? 'إجمالي الداخل (د.ل)' : 'Total In (LYD)';

  String get toolDca => isArabic ? 'شراء DCA' : 'DCA Buy';
  String get toolTakeProfit => isArabic ? 'جني الأرباح' : 'Take-Profit';
  String get toolCapital => isArabic ? 'إدارة رأس المال' : 'Capital & Risk';
  String get toolSimulator => isArabic ? 'محاكي الأسعار' : 'What-If Sim';

  String get budgetLydLabel => isArabic ? 'رأس المال المخصص (د.ل)' : 'Budget (LYD)';
  String get startPriceLydLabel => isArabic ? 'سعر البداية (د.ل)' : 'Start Price (LYD)';
  String get stepsCountLabel => isArabic ? 'عدد الدفعات' : 'Steps';
  String get stepDropPctLabel => isArabic ? 'نسبة الهبوط لكل دفعة (%)' : 'Drop / Step (%)';
  String get weightEqual => isArabic ? 'توزيع متساوٍ' : 'Equal';
  String get weightPyramid => isArabic ? 'متصاعد عند الهبوط' : 'Pyramid (Dip)';
  String get feePctLabel => isArabic ? 'العمولة (%)' : 'Fee (%)';
  String get finalUsdtLabel => isArabic ? 'إجمالي USDT النهائي' : 'Final USDT';
  String get newAvgCostLabel => isArabic ? 'المتوسط الجديد' : 'New Avg Cost';
  String get breakEvenPriceLabel => isArabic ? 'سعر التعادل الحقيقي' : 'Break-Even Sell';
  String get costImprovementLabel => isArabic ? 'تحسّن المتوسط' : 'Avg Improvement';
  String get dcaStepsTableTitle => isArabic ? 'جدول دفعات الشراء التدريجي DCA' : 'DCA Buy Steps';

  String get targetAvgTitle =>
      isArabic ? 'حاسبة تخفيض متوسط التكلفة العكسية' : 'Reverse Target Avg Cost';
  String get desiredAvgLabel => isArabic ? 'المتوسط المطلوب (د.ل)' : 'Desired Avg (LYD)';
  String get buyPriceLabel => isArabic ? 'سعر الشراء الجديد (د.ل)' : 'New Buy Price (LYD)';
  String get neededToBuyLabel => isArabic ? 'المطلوب شراؤه' : 'Required Buy';

  String get presetConservative => isArabic ? 'متحفظ' : 'Conservative';
  String get presetBalanced => isArabic ? 'متوازن' : 'Balanced';
  String get presetAggressive => isArabic ? 'طموح' : 'Aggressive';
  String get houseMoneyLabel => isArabic ? 'USDT مجاني بعد استرداد رأس المال' : 'House Money USDT';
  String get capitalRecoveredBadge => isArabic ? 'استرداد رأس المال ✓' : 'Capital Recovered ✓';
  String get tpTableTitle => isArabic ? 'سلم أهداف البيع وجني الأرباح' : 'Take-Profit Ladder';
  String get expectedProfitLabel => isArabic ? 'الربح المتوقع' : 'Expected Profit';
  String get remainingUsdtLabel => isArabic ? 'المتبقي (USDT)' : 'Remaining USDT';

  String get totalCapitalLabel => isArabic ? 'إجمالي رأس المال (د.ل)' : 'Total Capital (LYD)';
  String get bucketCore => isArabic ? 'أساسي (حفظ)' : 'Core Hold';
  String get bucketActive => isArabic ? 'تداول P2P' : 'Active P2P';
  String get bucketDip => isArabic ? 'احتياطي هبوط' : 'Dip Reserve';
  String get stopLossRiskLabel => isArabic ? 'أقصى مخاطرة (%)' : 'Max Risk (%)';
  String get maxRiskAmountLabel => isArabic ? 'أقصى خسارة مسموحة' : 'Max Risk Amount';
  String get spreadCost100Label => isArabic ? 'تكلفة السبريد لكل 100\$' : 'Spread / 100 USDT';
  String get targetProfitCardTitle =>
      isArabic ? 'حاسبة الربح المستهدف العكسية' : 'Reverse Target Profit';
  String get desiredProfitLydLabel =>
      isArabic ? 'الربح الصافي المطلوب (د.ل)' : 'Desired Profit (LYD)';
  String get targetSellPriceLabel =>
      isArabic ? 'سعر البيع المستهدف (د.ل)' : 'Target Sell Price (LYD)';

  String get simulatedPriceLabel =>
      isArabic ? 'السعر المتوقع (د.ل)' : 'Simulated Price (LYD)';
  String get scenarioTableTitle =>
      isArabic ? 'جدول سيناريوهات السعر' : 'Price Scenario Matrix';
  String get printPlanBtn => isArabic ? 'طباعة PDF' : 'Print PDF';
  String get sharePlanBtn => isArabic ? 'مشاركة' : 'Share';

  // @lydollar Libya Prices & Analysis tabs
  String get tabP2P => 'P2P';
  String get tabPrices => isArabic ? 'الأسعار' : 'Prices';
  String get tabAnalysis => isArabic ? 'التحليل' : 'Analysis';
  String get libyaPricesTitle =>
      isArabic ? 'أسعار السوق الليبي (@lydollar)' : 'Libya Market Prices (@lydollar)';
  String get catAll => isArabic ? 'الكل' : 'All';
  String get catCurrencies => isArabic ? 'العملات' : 'Currencies';
  String get catOfficial => isArabic ? 'الرسمي' : 'Official';
  String get catMetals => isArabic ? 'الذهب والفضة' : 'Metals';
  String get loadOlderHistoryBtn =>
      isArabic ? 'تحميل أرشيف أقدم من @lydollar' : 'Load older @lydollar archive';
  String get loadingOlderMsg =>
      isArabic ? 'جارٍ تحميل منشورات أقدم...' : 'Loading older posts...';
  String loadedOlderSuccess(int n) =>
      isArabic ? 'تم تحديث $n قراءة من الأرشيف' : 'Loaded $n archived readings';
  String get noLydollarDataYet => isArabic
      ? 'جارٍ سحب أسعار قناة @lydollar...'
      : 'Syncing prices from @lydollar...';
  String get compareWithP2P =>
      isArabic ? 'مقارنة مع USDT P2P' : 'Compare w/ USDT P2P';
  String get openTelegramChannel =>
      isArabic ? 'فتح قناة @lydollar' : 'Open @lydollar';
  String get analysisTitle =>
      isArabic ? 'التحليل والمقارنة والأخبار' : 'Analysis & News';
  String get crossMarketTitle =>
      isArabic ? 'مقارنة ذكية: P2P ↔ الكاش ↔ الصك ↔ الرسمي' : 'Cross-Market Comparison';
  String get usdtVsCash =>
      isArabic ? 'علاوة USDT على الدولار كاش' : 'USDT vs USD Cash Premium';
  String get checkVsCash =>
      isArabic ? 'فارق الصك عن الكاش' : 'Check vs Cash Spread';
  String get cashVsOfficial =>
      isArabic ? 'فارق الموازي عن الرسمي' : 'Parallel vs Official Gap';
  String get turkeyVsCash =>
      isArabic ? 'فارق حوالة تركيا عن الكاش' : 'Turkey Transfer vs Cash';
  String get momentumTitle =>
      isArabic ? 'زخم السوق والتغيّر (24س / 7أيام)' : 'Momentum (24H / 7D)';
  String get newsFeedTitle =>
      isArabic ? 'أخبار وتحليلات @lydollar' : '@lydollar Economic News';
  String get readArticle => isArabic ? 'قراءة التفاصيل' : 'Read Article';
  String get noNewsYet =>
      isArabic ? 'لا توجد أخبار محمّلة بعد.' : 'No economic news synced yet.';
  String get backupCloudTooltip =>
      isArabic ? 'التقارير والنسخ الاحتياطي' : 'Reports & Backup';
  String get pointsLabel => isArabic ? 'قراءة' : 'pts';
  String get historyTableTitle =>
      isArabic ? 'السجل التاريخي للقراءات' : 'Historical Readings';

  // v2.4.0 Multi-Source & Triangular Market Index
  String get triangularIndexTitle =>
      isArabic ? 'مؤشر السوق المثلث' : 'Triangular Market Index';
  String get tapPremiumForChart =>
      isArabic ? 'اضغط على العلاوة للشارت' : 'Tap premium for chart';
  String get triCashLabel => isArabic ? 'الدولار كاش' : 'USD Cash';
  String get triCheckLabel => isArabic ? 'الدولار صكوك' : 'USD Check';
  String get triUsdtLabel => 'USDT P2P';
  String get triCheckPremiumLabel =>
      isArabic ? 'علاوة الصكوك' : 'Check Premium';
  String get triP2pVsCashLabel =>
      isArabic ? 'فارق P2P عن الكاش' : 'P2P vs Cash';
  String get triParallelVsOfficialLabel =>
      isArabic ? 'فجوة الموازي عن الرسمي' : 'Parallel vs Official Gap';
  String get toolArbitrage =>
      isArabic ? 'كاش/صك/USDT' : 'Cash/Check/USDT';
  String get arbPairCashCheck =>
      isArabic ? 'كاش ⇄ صكوك' : 'Cash ⇄ Check';
  String get arbPairCashUsdt =>
      isArabic ? 'كاش ⇄ USDT' : 'Cash ⇄ USDT';
  String get arbPairCheckUsdt =>
      isArabic ? 'صكوك ⇄ USDT' : 'Check ⇄ USDT';
  String get arbAmountLabel =>
      isArabic ? 'المبلغ (USD / USDT)' : 'Amount (USD / USDT)';
  String get arbGrossDiffLabel =>
      isArabic ? 'الفرق الإجمالي' : 'Gross Diff';
  String get arbNetDiffLabel =>
      isArabic ? 'صافي الفرق / الربح' : 'Net Profit / Diff';
  String get arbFeeCostLabel =>
      isArabic ? 'تكلفة العمولات' : 'Fees Cost';
  String get arbBreakEvenLabel =>
      isArabic ? 'نقطة التعادل' : 'Break-Even Rate';
  String get keepScreenOnLabel =>
      isArabic ? 'إبقاء الشاشة مفتوحة' : 'Keep Screen On';
  String get keepScreenOnSubtitle => isArabic
      ? 'منع إطفاء الشاشة أثناء متابعة الأسعار الحية'
      : 'Prevent screen sleep while watching live prices';
  String get customCompareTitle =>
      isArabic ? 'بطاقة المقارنة السريعة' : 'Quick Compare Card';
  String get customizeBtn => isArabic ? 'تخصيص' : 'Customize';
  String get customizeSheetTitle =>
      isArabic ? 'تخصيص أسعار المقارنة' : 'Customize Compared Prices';
  String get customizeSheetHint => isArabic
      ? 'اختر أو أزل أي سعر من P2P أو السوق الليبي'
      : 'Add or remove any P2P or Libya market rate';
  String get p2pOnlyResetBtn => isArabic ? 'P2P فقط' : 'P2P Only';
  String get resetDefaultBtn => isArabic ? 'افتراضي' : 'Default';
  String get emptyCompareHint => isArabic
      ? 'اضغط تخصيص لإضافة أسعار للمقارنة'
      : 'Tap Customize to add prices to compare';
  String get customCompareChartTitle =>
      isArabic ? 'شارت المقارنة المخصّص' : 'Custom Comparison Chart';
  String get scalePriceMode => isArabic ? 'السعر' : 'Price';
  String get scalePercentMode => isArabic ? 'التغيّر %' : '% Change';
  String get selectChartPricesTitle =>
      isArabic ? 'اختر أسعار الشارت' : 'Choose Chart Series';
  String get selectChartPricesHint => isArabic
      ? 'اختر حتى 6 أسعار للمقارنة على نفس الرسم البياني'
      : 'Pick up to 6 prices to plot together';
  String get noChartDataYet => isArabic
      ? 'لا توجد نقاط تاريخية كافية لهذه الفترة'
      : 'Not enough historical points for this timeframe';
  String get alertCatProximity =>
      isArabic ? 'اقتراب سعرين' : 'Pair Proximity';
  String get alertFirstPrice => isArabic ? 'السعر الأول' : 'First Price';
  String get alertSecondPrice => isArabic ? 'السعر الثاني' : 'Second Price';
  String get alertCondCloserThan =>
      isArabic ? 'اقتربا لمسافة ≤' : 'Closer than ≤';
  String get alertCondFurtherThan =>
      isArabic ? 'ابتعدا لمسافة ≥' : 'Further than ≥';
  String get alertSamePriceError =>
      isArabic ? 'اختر سعرين مختلفين' : 'Pick two different prices';

  // v2.7.0 Pro Charts, Drawing Tools & Indicators
  String get modeNavigate => isArabic ? 'تنقل وتكبير' : 'Pan / Zoom';
  String get modeDraw => isArabic ? 'أدوات الرسم' : 'Draw';
  String get toolHline => isArabic ? 'خط أفقي' : 'H-Line';
  String get toolTrendline => isArabic ? 'اتجاه' : 'Trend';
  String get toolRuler => isArabic ? 'مسطرة' : 'Ruler';
  String get toolFibRet => isArabic ? 'فيبوناتشي' : 'Fib Ret';
  String get toolFibExt => isArabic ? 'امتداد فيبو' : 'Fib Ext';
  String get toolChannel => isArabic ? 'قناة سعرية' : 'Channel';
  String get toolBox => isArabic ? 'منطقة' : 'Zone';
  String get toolNote => isArabic ? 'ملاحظة' : 'Note';
  String get undoBtn => isArabic ? 'تراجع' : 'Undo';
  String get clearDrawingsBtn => isArabic ? 'مسح الكل' : 'Clear';
  String get hlineToAlertBtn =>
      isArabic ? 'تحويل الخط لتنبيه' : 'Line → Alert';
  String get indEmaSma => 'EMA/SMA';
  String get indBollinger => 'BOLL';
  String get indRsi => 'RSI 14';
  String get indMacd => 'MACD';
  String get indAutoSr => isArabic ? 'دعم/مقاومة' : 'Auto S/R';
  String get overlapOnlyLabel => isArabic ? 'المشتركة' : 'Overlap';
  String get fullRangeLabel => isArabic ? 'الكاملة (متقطع)' : 'Full (Dashed)';
  String get vsCurrentLabel => isArabic ? 'عن الحالي' : 'vs Live';
  String get noteDialogTitle => isArabic ? 'إضافة ملاحظة على الشارت' : 'Add Chart Note';
  String get noteDialogHint => isArabic ? 'اكتب نص الملاحظة...' : 'Enter note text...';

  // v2.8.0 Alshasha-style Live Calculator Tab
  String get tabCalculator => isArabic ? 'الحاسبة' : 'Calc';
  String get calcTitle => isArabic ? 'الحاسبة' : 'Calculator';
  String get calcSubtitle => isArabic
      ? 'حوّل بين الدينار والعملات والذهب وUSDT بسعر اللحظة'
      : 'Convert LYD, FX, Gold & USDT at live rates';
  String get calcCatParallel => isArabic ? 'موازي' : 'Cash';
  String get calcCatChecks => isArabic ? 'صكوك' : 'Checks';
  String get calcCatP2p => 'P2P';
  String get calcCatOfficial => isArabic ? 'رسمي' : 'Official';
  String get calcCatMetals => isArabic ? 'ذهب' : 'Gold';
  String get calcYouPay => isArabic ? 'تدفع' : 'You Pay';
  String get calcYouReceive => isArabic ? 'تستلم' : 'You Receive';
  String get calcPickAsset => isArabic ? 'اختر العملة أو الأصل' : 'Select Asset';
  String get calcCommission => isArabic ? 'العمولة' : 'Commission';
  String get calcCommBuy => isArabic ? 'شراء (+)' : 'Buy (+)';
  String get calcCommSell => isArabic ? 'بيع (−)' : 'Sell (−)';
  String get calcCommPercent => '%';
  String get calcCommFixed => isArabic ? 'ثابت' : 'Fixed';
  String get calcBeforeComm => isArabic ? 'قبل العمولة' : 'Gross';
  String get calcCommAmount => isArabic ? 'قيمة العمولة' : 'Fee';
  String get calcByOfficial => isArabic ? 'بالرسمي' : 'Official';
  String get calcByCash => isArabic ? 'بالكاش' : 'Cash';
  String get calcByP2p => isArabic ? 'بـ P2P' : 'P2P';
  String get calcCopyBtn => isArabic ? 'نسخ' : 'Copy';
  String get calcShareBtn => isArabic ? 'مشاركة' : 'Share';
  String get calcLogWalletBtn =>
      isArabic ? 'تسجيل في محفظتي' : 'Log to Wallet';
  String get calcCopiedMsg =>
      isArabic ? 'تم نسخ نتيجة التحويل' : 'Quote copied';
  String get calcLoggedMsg =>
      isArabic ? 'تم تسجيل العملية في محفظتك' : 'Logged to wallet';
  String get calcEditRateTitle =>
      isArabic ? 'تعديل سعر التحويل مؤقتاً' : 'Override Rate';
  String get calcResetRateBtn => isArabic ? 'السعر الحي' : 'Live Rate';

  // v2.8.2 Binance Receipt-Exact Wallet Entry
  String get txModeByLyd =>
      isArabic ? 'بالمبلغ د.ل (بايننس)' : 'By LYD (Binance)';
  String get txModeGrossUsdt =>
      isArabic ? 'USDT قبل الرسوم' : 'Gross USDT';
  String get txModeNetUsdt =>
      isArabic ? 'USDT الصافي' : 'Net USDT';
  String get txLydTotalLabel =>
      isArabic ? 'مبلغ العملة المحلية (د.ل)' : 'Fiat Amount (LYD)';
  String get txNetAddedLabel =>
      isArabic ? 'الصافي المضاف لمحفظتك' : 'Net Added to Wallet';
  String get txNetDeductedLabel =>
      isArabic ? 'المخصوم من محفظتك' : 'Deducted from Wallet';
  String get txGrossBeforeFeeLabel =>
      isArabic ? 'الكمية قبل الرسوم' : 'Gross Before Fee';
  String get txActualTotalLydLabel =>
      isArabic ? 'الإجمالي الفعلي بالدينار' : 'Actual Total (LYD)';

  // v2.9.0 Binance-Style Portfolio Sparkline & Scrubbing Curve
  String get estTotalValue =>
      isArabic ? 'القيمة الإجمالية المقدرة' : 'Est. Total Value';
  String get todaysPnl =>
      isArabic ? 'أرباح وخسائر اليوم' : "Today's PNL";
  String get modeLydShort => isArabic ? 'د.ل' : 'LYD';
  String get modeUsdtShort => 'USDT';
  String get modePnlShort => isArabic ? 'الربح' : 'P&L';
  String get modeLydTitle =>
      isArabic ? 'القيمة الإجمالية المقدرة' : 'Est. Total Value';
  String get modeUsdtTitle =>
      isArabic ? 'إجمالي رصيد المحفظة' : 'Total USDT Balance';
  String get modePnlTitle =>
      isArabic ? 'صافي الربح والخسارة' : 'Net Profit & Loss';
  String get tf1d => isArabic ? '1 يوم' : '1D';
  String get tf7d => isArabic ? '7 أيام' : '7D';
  String get tf1m => isArabic ? '1 شهر' : '1M';
  String get tf6m => isArabic ? '6 أشهر' : '6M';
  String get tf1y => isArabic ? '1 سنة' : '1Y';
  String get scrubToInspect => isArabic
      ? 'اسحب على المنحنى لاستعراض القيمة التاريخية'
      : 'Drag across curve to inspect history';

  // v2.10.0 Local Binance P2P Screenshot Import
  String get addTxChooseMethod =>
      isArabic ? 'اختر طريقة الإضافة' : 'Add Transaction Method';
  String get addTxClassicTitle =>
      isArabic ? 'إدخال كلاسيكي (يدوي)' : 'Classic Manual Entry';
  String get addTxClassicDesc => isArabic
      ? 'أدخل المبلغ والسعر والرسوم يدوياً'
      : 'Enter amount, price & fee manually';
  String get addTxFromImageTitle =>
      isArabic ? 'من صورة / صور بايننس' : 'From Binance Screenshot(s)';
  String get addTxFromImageDesc => isArabic
      ? 'تحليل محلي تلقائي بالعربية والإنجليزية (صورة أو عدة صور)'
      : '100% local OCR for Arabic & English (single or batch)';
  String get scanningReceipts =>
      isArabic ? 'جاري تحليل الصور محلياً...' : 'Scanning screenshots locally...';
  String get receiptVerifiedBadge =>
      isArabic ? 'متطابق رياضياً 100%' : 'Math Verified 100%';
  String get receiptCheckBadge =>
      isArabic ? 'يرجى مراجعة الأرقام/الاتجاه' : 'Please verify fields';
  String get receiptDuplicateBadge =>
      isArabic ? 'طلب مكرر (مسجل مسبقاً)' : 'Duplicate (already logged)';
  String get receiptParseFailed => isArabic
      ? 'تعذّر استخراج تفاصيل طلب بايننس من هذه الصورة'
      : 'Could not extract Binance P2P details from this image';
  String get batchReviewTitle =>
      isArabic ? 'مراجعة الطلبات المستخرجة' : 'Review Extracted Orders';
  String get saveSelectedBtn => isArabic ? 'حفظ المحدد' : 'Save Selected';
  String get importedSuccessMsg =>
      isArabic ? 'تمت إضافة المعاملات إلى محفظتك' : 'Transactions added to wallet';

  // v2.11.0 Wallet Average Buy Line on Charts
  String get walletAvgBuyShort => isArabic ? 'متوسط الشراء' : 'Avg Buy';
  String get walletAvgBuyChartLabel =>
      isArabic ? 'متوسط سعر الشراء' : 'Avg Buy Price';
  String get showWalletAvgBuySetting => isArabic
      ? 'إظهار متوسط الشراء على الشارتات'
      : 'Show Avg Buy on Charts';
  String get showWalletAvgBuySubtitle => isArabic
      ? 'يعرض خط متوسط تكلفة الشراء من محفظتك فوق الشارتات'
      : 'Overlays your Wallet average buy cost line on charts';

  // v3.0.0 TradingView Studio Replica & App-Wide Auto/Country Timezone
  String get timezoneSetting =>
      isArabic ? 'التوقيت الزمني (حسب البلد)' : 'Timezone (By Country)';
  String get timezoneAutoDesc =>
      isArabic ? 'يطابق ساعة الهاتف تلقائياً' : 'Auto-matches device clock';
  String get magnetMode => isArabic ? 'مغناطيس' : 'Magnet';
  String get rotateScreen => isArabic ? 'تدوير' : 'Rotate';
  String get goToLatest => isArabic ? 'آخر سعر' : 'Latest';
  String get deleteDrawing => isArabic ? 'حذف' : 'Delete';
  String get drawingSelectedHint => isArabic
      ? 'اضغط على أي رسم لتعديل لونه أو حذفه'
      : 'Tap any drawing to recolor or delete';

  // v3.1.0 Dual-Ledger Wallet, Reclassifier, Source Classification & Pinned Charts
  String get txDepositLyd => isArabic ? 'إيداع د.ل' : 'LYD In';
  String get txWithdrawLyd => isArabic ? 'سحب د.ل' : 'LYD Out';
  String get walletLydCash => isArabic ? 'كاش المحفظة (د.ل)' : 'Wallet LYD Cash';
  String get walletTotalEquity =>
      isArabic ? 'إجمالي المحفظة (USDT + كاش)' : 'Total Equity (USDT + Cash)';
  String get dipTradingGain => isArabic ? 'مكسب تداول الهبوط' : 'Dip Trade Gain';
  String get fundingExternalBuy => isArabic ? 'مال خارجي جديد' : 'New External Cash';
  String get fundingWalletCashBuy =>
      isArabic ? 'من كاش المحفظة د.ل' : 'From Wallet LYD Cash';
  String get fundingWalletCashSell =>
      isArabic ? 'إبقاء د.ل بالمحفظة (تداول)' : 'Keep LYD in Wallet (Trade)';
  String get fundingExternalSell =>
      isArabic ? 'سحب خارج المحفظة' : 'Withdraw Outside Wallet';
  String get fundingModeBuyTitle =>
      isArabic ? 'مصدر الدفع بالدينار' : 'LYD Funding Source';
  String get fundingModeSellTitle =>
      isArabic ? 'وجهة المبلغ بالدينار' : 'LYD Proceeds Destination';
  String get reclassifyBtn => isArabic ? 'تصنيف المعاملات' : 'Classify Txs';
  String get reclassifyTitle =>
      isArabic ? 'تصنيف المعاملات القديمة والجديدة' : 'Classify Transactions';
  String get reclassifySubtitle => isArabic
      ? 'حدّد هل الأموال من رأس مال خارجي أم تدوير من كاش المحفظة لحساب الربح الفعلي بدقة'
      : 'Choose external capital vs recycled wallet cash for exact true P&L';
  String get smartAutoClassifyBtn =>
      isArabic ? 'تطبيق التصنيف الذكي التلقائي' : 'Apply Smart Auto-Classify';
  String get resetAllExternalBtn =>
      isArabic ? 'الكل مال خارجي' : 'All External';
  String get saveClassificationBtn =>
      isArabic ? 'حفظ التصنيف' : 'Save Changes';
  String get livePreviewLabel => isArabic ? 'معاينة فورية' : 'Live Preview';
  String get txNowLabel => isArabic ? 'الآن' : 'Now';
  String get txRealizedLabel => isArabic ? 'محقق' : 'Realized';
  String get txDipSavedLabel => isArabic ? 'وفر هبوط' : 'Dip Gain';
  String get lydCashAmountLabel => isArabic ? 'المبلغ بالدينار (د.ل)' : 'Amount (LYD)';
  String get externalCapitalIn => isArabic ? 'رأس المال الخارجي' : 'External Capital In';
  String get externalWithdrawnOut => isArabic ? 'المسحوبات الخارجية' : 'External Out';

  // Source Classification & Pinned Custom Charts
  String get filterBySource => isArabic ? 'المصدر' : 'Source';
  String get allSources => isArabic ? 'الكل' : 'All';
  String get groupBySource => isArabic ? 'تجميع حسب المصدر' : 'Group by Source';
  String get pinnedCustomChartsTitle =>
      isArabic ? 'الشارتات المخصصة المثبتة' : 'Pinned Custom Charts';
  String get createCustomChartBtn =>
      isArabic ? 'شارت مخصص جديد' : 'New Custom Chart';
  String get editCustomChartTitle =>
      isArabic ? 'تعديل الشارت المخصص' : 'Edit Custom Chart';
  String get chartTitleLabel => isArabic ? 'اسم الشارت' : 'Chart Title';
  String get chartTitleHint => isArabic
      ? 'مثال: مقارنة الدولار كاش بين المصادر'
      : 'e.g. USD Cash Across Sources';
  String get pinToHomeLabel =>
      isArabic ? 'تثبيت في الشاشة الرئيسية' : 'Pin to Home Screen';
  String get unpinChartAction =>
      isArabic ? 'إلغاء التثبيت' : 'Unpin';
  String get deleteChartAction => isArabic ? 'حذف الشارت' : 'Delete Chart';
  String get editChartAction => isArabic ? 'تعديل الشارت' : 'Edit Chart';
  String get selectAtLeastOnePrice => isArabic
      ? 'اختر سعراً واحداً على الأقل'
      : 'Select at least one price series';
  String get presetCashAcrossSources =>
      isArabic ? 'الدولار كاش عبر المصادر' : 'USD Cash Across Sources';
  String get presetP2pVsSources =>
      isArabic ? 'P2P ضد الكاش والصك' : 'P2P vs Cash & Check';
  String get styleCandles => isArabic ? 'شموع' : 'Candles';
  String get styleLineArea => isArabic ? 'مساحة' : 'Area';
  String get save => isArabic ? 'حفظ' : 'Save';

  // Live Android Notification Price Listener
  String get notifCaptureTitle => isArabic
      ? 'التقاط الأسعار من الإشعارات لحظياً'
      : 'Live Notification Price Capture';
  String get notifCaptureSubtitle => isArabic
      ? 'يسجل أسعار الدولار كاش وصك من إشعارات الشاشة أو تيليجرام تلقائياً في شارت الدقيقة و5 دقائق'
      : 'Auto-records cash/check USD alerts from Alshasha or Telegram into 1m/5m charts';
  String get notifPermGranted => isArabic ? 'مفعّل ويعمل بالخلفية' : 'Active in background';
  String get notifPermNeeded => isArabic ? 'غير مفعّل — اضغط لمنح الإذن' : 'Disabled — tap to enable';
  String get openNotifSettingsBtn => isArabic ? 'إعدادات الإذن' : 'Enable';

  // Themes & Default Price Source
  String get appThemeLabel => isArabic ? 'مظهر التطبيق (الثيم)' : 'App Theme';
  String get defaultSourceTitle =>
      isArabic ? 'المصدر الافتراضي للأسعار' : 'Default Price Source';
  String get defaultSourceSubtitle => isArabic
      ? 'يُعتمد افتراضياً في جميع التبويبات والتحاليل والحاسبة والتقارير ما لم تغيّره يدوياً'
      : 'Used by default across all tabs, analysis, calculator & reports unless overridden';
  String get defaultSourceAuto => isArabic ? 'تلقائي (الأحدث)' : 'Auto (Latest)';

  // P2P Order Book, Depth & Liquidity Map Tab
  String get tabP2PDepth => isArabic ? 'الطلبات' : 'Depth';
  String get p2pDepthTitle =>
      isArabic ? 'تحليل طلبات وسيولة سوق P2P' : 'P2P Order Book & Liquidity';
  String get subTabOrderBook => isArabic ? 'قائمة الطلب' : 'Order Book';
  String get subTabDepthChart => isArabic ? 'مخطط الطلبات' : 'Depth Chart';
  String get subTabTradesFlow => isArabic ? 'المنفذة والملغاة' : 'Filled & Cancelled';
  String get subTabLiqMap => isArabic ? 'خريطة السيولة' : 'Liq Map';
  String get liveModeLabel => isArabic ? 'مباشر' : 'Live';
  String get refDateModeLabel => isArabic ? 'تاريخ مرجعي' : 'Ref Date';
  String get pickRefDateTitle =>
      isArabic ? 'اختر تاريخاً مرجعياً للمقارنة' : 'Pick Reference Snapshot';
  String get noRefSnapshots => isArabic
      ? 'لا توجد لقطات مرجعية محفوظة بعد — يتم الحفظ تلقائياً كل دقيقة'
      : 'No saved snapshots yet — auto-captured every minute';
  String get buyLiquidityLabel => isArabic ? 'سيولة الشراء (USDT)' : 'Buy Liquidity';
  String get sellLiquidityLabel => isArabic ? 'سيولة البيع (USDT)' : 'Sell Liquidity';
  String get filledEstLabel => isArabic ? 'منفّذ (تقديري)' : 'Filled (Est.)';
  String get cancelledEstLabel => isArabic ? 'ملغي / مسحوب' : 'Cancelled / Pulled';
  String get addedOrdersLabel => isArabic ? 'طلبات جديدة' : 'New Ads';
  String get repricedOrdersLabel => isArabic ? 'تعديل سعر' : 'Repriced';
  String get maxWallBelow => isArabic ? 'أكبر تجمع أسفل السعر' : 'Max Liq. Below';
  String get maxWallAbove => isArabic ? 'أكبر تجمع أعلى السعر' : 'Max Liq. Above';
  String get slippageCalcTitle =>
      isArabic ? 'تأثير السيولة والانزلاق السعري (Slippage)' : 'Liquidity & Slippage Impact';
  String get whaleConcentrationTitle =>
      isArabic ? 'تمركز كبار التجار (الحيتان)' : 'Whale Concentration';
  String get allPaymentMethods => isArabic ? 'كل طرق الدفع' : 'All Payments';
  String get eraserToolLabel => isArabic ? 'ممحاة' : 'Eraser';
}
