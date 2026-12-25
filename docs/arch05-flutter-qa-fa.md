# گزارش کنترل کیفیت Flutter | ASOUD-ARCH-05

## خط مبنا و وابستگی‌ها

| مورد | نسخه یا شناسهٔ آزمایش‌شده |
| --- | --- |
| مخزن `mohamadi121/flutter-asoud-erp` | `64b896550972c033c88cc42b5049b78a998f87a8`، شاخهٔ آزمایشی `feat/asoud-arch-05` |
| برنامه و محدودیت SDK | `0.34.1+58`، `>=3.4.0 <4.0.0` در `pubspec.yaml` |
| Flutter | پایدار `3.47.1`، framework `6655482ec06e547f90abf8ae7590466f4415978d`، engine `5d531788691ec3404cac0cee66ead4007b177363` |
| Dart و DevTools | `3.13.1` و `2.60.0` |
| اجرا و CI | Windows `10.0.26300.10251`. CI روی `ubuntu-latest` به Flutter `3.47.1` مقید است. |
| وابستگی‌های نصب‌شدهٔ مرتبط | `sqflite 2.4.3`، `sqflite_common_ffi 2.4.3`، `sqlite3 3.7.0`، `shared_preferences 2.5.5`، `flutter_secure_storage 10.0.0`، `dio 5.11.0`، `dio_cookie_manager 3.5.0`، `crypto 3.0.7` |
| فهرست کامل نسخه‌های حل‌شده | [`pubspec.lock`](../pubspec.lock)، SHA-256 `da441d6cd9cd6d79eca82530d07a94cf383814c52a0da3ac2262e91bf7a3e939` |

## مهاجرت دستگاه و محدودهٔ دسترسی

- پایگاه `asoud_erp_local_v1.db` از نسخه‌های ۱ و ۲ به نسخهٔ ۳ می‌رسد. ستون‌های تلاش مجدد نسخهٔ ۲ و دادهٔ قابل خواندن حفظ می‌شوند. ارتقای نسخه و نگهداری ردیف خراب SQLite در تراکنش ارتقا انجام می‌شود.
- صف `asoud_offline_mutations_v1` پس از ثبت ماندگار در SQLite پاک‌سازی می‌شود. در صورت توقف برنامه بین ثبت SQLite و پاک‌سازی Preferences، رسید انتقال از تکرار جلوگیری می‌کند. ردیف دارای شناسه، زمان، عملیات و محدودهٔ معتبر با همان شناسه و Payload به صف می‌رود. موارد فاقد محدوده، شناسهٔ برخوردی، قالب ناسازگار و فایل JSON خراب در `local_queue_migration` برای بازبینی نگهداری می‌شوند. منبع نامطمئن به کاربر، سرور یا شرکت فعلی نسبت داده نمی‌شود.
- شناسهٔ صف و کلید ارسال رکورد سالم مستقل از شناسهٔ Employee و هویت مشترک باقی می‌مانند. برنامه فقط در سازوکار فعلی `party.save_party` و بعد از موفقیت تأییدشدهٔ سرور، نسخهٔ ویرایش بعدی همان شخص را در همان سرور، کاربر و دفتر به‌روز می‌کند. تغییر شناسهٔ شخص یا استخدام روی دستگاه به یک نگاشت تأییدشده نیاز دارد.
- `LocalDatabaseStore.migrationIssueCounts()` گزارش فقط‌خواندنی تعداد بر اساس علت است. گزارش عمومی شامل شناسه، حساب، نام شرکت و Payload نیست. دادهٔ بایگانی‌شده جزو صف قابل ارسال یا Cache قابل نمایش نیست. بازیابی محتوای آن فقط از نسخهٔ ایزولهٔ پایگاه دستگاه با احراز انتساب رکورد مجاز است. برای موارد نامنتسب، تصمیم اپراتور مجاز دربارهٔ بازیابی لازم است.
- صف درخواست‌ها مالک، سرور، دفتر تأییدشده و تطابق شرکت ثبت‌شده با محتوای درخواست را می‌سنجد. پس از ورود به دفتر دیگر، موضوع، ارسال و حذف درخواست دفتر قبلی در دسترس نیستند. خطای لغو یا انقضای نشست موجب توقف ارسال می‌شود. دریافت پاسخ دیرهنگام و ویرایش تکراری با کلید قبلی بررسی شده است.
- `SessionPreferences` و `SessionRecordStore` برای نمایندگی در حافظهٔ همان نشست می‌مانند. تنظیمات و صف کاربر دیگر هنگام پاک‌سازی Cache یا تغییر دفتر حذف نمی‌شوند. نقش‌های مدیر شرکت، گروه، شعبه، کارشناس HR، مدیر مستقیم، کارمند و کاربر غیرمجاز در UI بر اساس توانایی‌های صادرشده از سرور کنترل می‌شوند. صلاحیت استفاده از API و نقش غیرفعال با شواهد Backend آزمایشی ارزیابی می‌شود.

## ماتریس رگرسیون

«فعال» در این جدول به معنی وجود مسیر و نتیجهٔ رفتاری مثبت در تست‌های مشخص‌شده است. ردیف‌ها دربارهٔ تست Flutter روی Fixture هستند. پذیرش دسترسی، تغییر داده و هم‌زمانی روی سرور به گزارش Backend وابسته است. ستون آخر مشخص می‌کند آیا رفتار جدید برای پذیرش مدیر پروژه وجود دارد.

| قابلیت | خط مبنا | بستهٔ ۵ | شواهد اجراشده | تغییر رفتار یا تصمیم |
| --- | --- | --- | --- | --- |
| ثبت دفتر، شرکت، گروه و شعبه | فعال | فعال | `office_creation_flow_test`، `offices_page_test`، `test/features/office_setup/` | مسیرها حفظ شدند. |
| تنظیمات اولیه و حسابداری دفتر | فعال | فعال | `test/features/base_setup/`، `accounting_setup_pages_test`، `office_access_profiles_test` | مسیرها حفظ شدند. |
| مدیریت اشخاص و ویرایش نسخه‌دار | فعال | فعال | `test/features/parties/`، `offline_sync_party_rebase_test` | ارسال آفلاین به محدودهٔ ثبت‌شده محدود است. |
| ثبت، فهرست و مشاهدهٔ پرسنل | فعال | فعال | `personnel_add_screen_test`، `personnel_test`، `personnel_restore_test` | مسیرها حفظ شدند. |
| ویرایش پرونده، سوابق، بیمه | فعال | فعال | `personnel_record_edit_test`، `personnel_file_modules_test`، `personnel_file_legacy_test`، `personnel_sections_test` | مسیرها حفظ شدند. |
| حساب بانکی، اعتبارسنجی، پیش‌نویس حقوق و مزایا | فعال | فعال | `personnel_bank_test`، `personnel_bank_offline_test`، `personnel_compensation_repository_test` | شمارهٔ کامل و نوشتن اطلاعات حساس از مسیر مجاز آنلاین می‌گذرند. |
| چارت سازمانی و انتقال/ارتقا | فعال | فعال | `organization_chart_test`، `organization_assignments_test`، `organization_offline_queue_test` | نگاشت و ثبت استاندارد حفظ شدند. |
| قراردادها، احکام استخدامی و تغییر حقوق | فعال | فعال | `test/features/hr/contracts/`، `hiring_orders_page_test`، `salary_change_orders_page_test`، `order_print_response_test` | چاپ و نسخه‌های قبلی تحت آزمون‌اند. |
| گواهی اشتغال به کار و معرفی‌نامه | فعال | فعال | `employment_certificate_test`، `personnel_introduction_letter_test`، `personnel_introduction_designer_golden_test` | ساخت، نمایش و چاپ تحت آزمون‌اند. |
| فایل‌ها، پیوست‌ها و چاپ اسناد | فعال | فعال | `personnel_documents_test`، `hr_document_print_test`، `frappe_client_download_test` | دانلود با مجوز و خطای رد دسترسی بررسی شد. |
| حضور و غیاب و آفلاین | فعال | فعال | `attendance_queued_feedback_test`، `personnel_file_attendance_test`، `frappe_replay_transport_test` | محدودهٔ ثبت‌شده و شناسهٔ عملیات حفظ می‌شوند. |
| مرخصی، تردد، مأموریت و اضافه‌کاری | فعال | فعال | `test/features/request_templates/`، `hr_leave_mission_overtime_presets_test`، `test/features/workflows/` | صف و نمایش پیش‌نویس به دفتر جاری محدود شده است. |
| پنل شخصی کارکنان | فعال | فعال | `test/features/employee/`، `employee_home_page_test`، `personnel_file_capabilities_test` | پروندهٔ خود و نبود دسترسی‌های مدیریتی بررسی شدند. |
| نشست، نمایندگی، نقش‌ها و دسترسی | فعال | فعال | `persistent_session_test`، `test/core/auth/`، `office_access_profiles_test`، `test/features/roles/` | پس از تغییر دفتر، پیش‌نویس و عملیات دفتر قدیم از صف رابط حذف می‌شوند و محلی می‌مانند. |
| گردش کار، فرم‌ساز و فایل‌های Excel | فعال با اختلاف تصویری شناخته‌شده | فعال با اختلاف تصویری خط مبنا | `test/features/workflows/`، `test/features/form_builder/`، `test/features/request_types/` و Golden | تغییر عمدی در فرم یا گردش کار وجود ندارد. اختلاف تصویری مستقل ثبت شده است. |
| گزارش‌ها، حساب‌ها، خرید، اسناد مالی، تقویم و دبیرخانه | فعال | فعال | `test/features/reports/`، `test/features/accounting/`، `test/features/purchase/`، `test/features/vouchers/`، `test/features/calendar/`، `secretariat_offline_test` | مسیرهای فعلی تحت آزمون رگرسیون‌اند. |
| صف، پاک‌سازی Cache و بازیابی دادهٔ ناسازگار | نقص در نسخهٔ قدیمی | اصلاح شد | `local_database_migration_test`، `offline_sync_owner_scope_test`، `offline_sync_retry_test`، `offline_session_switch_test`، `persistent_session_test` | تأیید مدیر پروژه برای انتشار نسخهٔ ۳ و شیوهٔ رسیدگی به رکوردهای نامنتسب لازم است. |

## اجرا، پذیرش و بازگشت

- آزمون‌های قرمز ابتدا روی رفتار بستهٔ ۴ اجرا شدند. باز کردن Preferences با JSON خراب شکست می‌خورد و درخواست دفتر دیگر در صف دیده می‌شد. آزمون ردیف برخوردی نیز نبود گزارش بازیابی را نشان داد. نتیجهٔ ثبت‌شدهٔ اجرای انتخابی نسخهٔ اصلاح‌شده برای `test/core/offline` و `test/core/network` برابر ۱۳۱ قبولی بود.
- `flutter test --no-pub --exclude-tags golden --reporter expanded` روی Worktree جداگانهٔ خط مبنا با ۲٬۹۹۱ قبولی و یک مورد اجرا‌نشده و در بستهٔ ۵ با ۲٬۹۹۵ قبولی و یک مورد اجرا‌نشده پایان یافت. `flutter analyze --no-pub` در نسخهٔ اصلاح‌شده بدون ایراد بود. گزارش‌های محلی اجرا `arch05-flutter-baseline-suite.log`، `arch05-flutter-final-suite.log`، `arch05-flutter-offline-final.log` و `arch05-flutter-analyze-final.log` هستند.
- CI مجموعهٔ `flutter analyze` و `flutter test --exclude-tags golden` را به‌عنوان کنترل اصلی اجرا می‌کند. کار مستقل تصویری همهٔ سناریوهای دارای برچسب `golden` و تصاویر اختلاف هر زیردایرکتوری را جمع‌آوری می‌کند. هیچ تصویر خط مبنا در این بسته بازتولید نشد.
- اجرای تصویری با `flutter test --no-pub --tags golden --reporter expanded` در هر دو نسخه ۸ قبولی، ۱۲ ردِ اجرا و ۱۹ اختلاف تصویر داشت. مقایسه بر اساس مسیر فایل و نام تست، همان ۱۹ مورد را نشان داد. گروه‌ها شامل فرم‌ساز (۹)، فرم درخواست جدید (۱)، حسابداری و سال مالی (۲)، پرسنل (۳) و گردش کار (۴) بودند. هیچ مورد تازه یا حذف‌شده‌ای در فهرست اختلاف‌ها وجود نداشت.
- پروژهٔ دستگاه Android به یک دستگاه یا شبیه‌ساز و Bench آزمایشی با داده‌ها و نشست مصنوعی نیاز دارد. تلاش اجرای `integration_test/personnel_file_test.dart` روی Windows به‌علت نبود هدف Windows در این پروژه به اجرای سناریو نرسید. آزمون‌های SQLite FFI و Widget پوشش محلی هستند و گزارش پذیرش سرتاسری موبایل جداست.
- برای نصب در محیط تأییدشده، ابتدا ارسال و وضعیت رسیدهای سرور بررسی شود. با برنامهٔ بسته از پایگاه SQLite و Preferences و فایل‌های WAL همراه آن نسخهٔ پشتیبان هماهنگ تهیه شود. ارتقا ابتدا روی نسخهٔ آزمایشی و با شمارش ردیف‌های قبل و بعد و گزارش علت‌ها انجام شود. برای بازگشت پس از ارتقا، نسخهٔ قبلی با نسخهٔ پشتیبان جفت‌شدهٔ پیش از مهاجرت بازگردانده شود. قبل از بازیابی، نسخهٔ دستگاه پس از ارتقا برای بررسی نوشته‌های تازه و رسید احتمالی سرور نگه داشته شود. فایل SQLite جدید مستقیماً با نسخهٔ قدیمی باز نشود.
