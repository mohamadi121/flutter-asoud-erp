# Changelog

## Unreleased

- Notifications follow-up: preserve equal-timestamp pages during refresh; pass selected
  announcement audience scope to the existing picker and reset incompatible audience choices.
  No style or navigation redesign; executable verification not performed.

- Notifications: refresh the authorized loaded window without clearing the list or
  filter, reject stale session/office responses, route ordinary correspondence to its
  existing detail, and refresh home counts. Extend the existing announcements page
  with backend-authorized editing, publication, audiences, dates and revision checks.
  Add optional native notification/email preferences to existing settings.
  Requires the matching notification backend migration. Static review only; no local
  tests, build, analyzer or lint were run and device layouts remain unverified.

- Access: simplify the existing profile editor to dependent module/section/document selectors, independent CRUD and specialized/sensitive groups; add server preview, affected-user confirmation and explicit live-link/freeze controls. Refresh scoped navigation, open create-only accounting/secretary forms and preserve protected-admin server identity. Static review only; tests/build/analyzer/CI not run.

- CI #763: model designated administrators with explicit site authority; pass accounting edit capabilities into injected page tests, provide HR document grants, and keep denied-user assertions. Preserve the golden baseline. Use cancellable test-zone session streams and explicitly expand the locked permission section. No local test, analyzer or build was run.

- Access CI fixtures: provide authorized accounting sessions and explicit personnel/document edit grants; keep denied-user assertions and align read-only organization navigation and unavailable-module counts with the current UI. Scroll nested permission groups into view before interaction. No local tests were run.

- Access: consume official site identity and real action keys; show measured,
  locked grants for the selected administrator, per-office catalog/forms and
  explicit gaps. Reuse the access page for primary-owner lifecycle and native
  grant sync, reachable before office setup. Reject stale authority responses.
  Requires paired backend ownership migration; no live owner was selected.
  Static review only; tests, build, analyze and CI were not executed.

- Access: Use office-scoped access across navigation, profiles, personnel, forms and secretariats. Show the authoritative administrator as locked and preserve editable delegated grants. Requires matching backend.

- Directives: authorized cross-office viewing with confirmed office switching before actions; server draft/file grants; private recovery acknowledgement; cancelled executor history labels and bounded recovery navigation. Requires matching directive API changes. No tests, build, analyze or CI were executed.

- Directives: use the existing cartable and action forms for scoped pending-receipt lookup, manager replacement, cancellation and extension; retain Asoud visuals and secure metadata only. Requires paired backend; tests and CI were not run.

- Directives: route all sensitive actions online, recover and retire private staging files, show executor start/report dates and return reasons, and filter actual directive states without changing Asoud layout. Requires matching backend; no local tests, analyzer or build.

- Parties: keep an unchanged balance type out of general profile saves so ordinary edits and creation do not become financial writes. Repair CI analyzer findings and update tests for exact record reloads and the expanded directory filters.

- Parties: server-filtered paging, exact record reloads and action grants replace stale directory cache merging; pending drafts remain stored. Existing dossier screens now expose native contacts, addresses, bank accounts, categories, history, status reasons and bounded XLSX import/export. Both detail routes use the existing accordion page. Banking/credit values are excluded from persisted party cache; office/session changes hide retained dossier state. Person and organization forms keep one creation request ID across retries. Android contact sharing uses the system chooser; calls/maps use the existing URL launcher. Requires paired party backend and migration. No local tests, analysis, lint or build were run; see `docs/parties-delivery-2026-12-29.md`.

- HR navigation: remove the duplicate HR card from More and use the live backend HR dashboard entry decision in Operations, including at the existing pre-navigation recheck. Keep the existing Asoud card style and offline preview. Requires the paired backend endpoint. Local tests and CI were not run.

- HR: show effective native working days and approved hourly leave, provide scoped future holiday maintenance and authorized management reports alongside existing financial reports. Reuse existing HR screens; no analyzer, tests or build run.

- Secretariat: connect existing operation cards to formal incoming/outgoing letters,
  authorized draft editing, official registration, native workflow detail, delivery
  evidence, void/archive, paged filters, live counts, print and current-page CSV.
  Add internal replies/history, independent file access and session invalidation.
  Requires the paired backend migration/API. Widget regressions at 320/390/430 px
  are authored, not executed; no local tests, analyzer or build and no CI edits.

- Connect the signed-in HR and Secretariat internal-correspondence destinations
  to paged inbox/sent/draft/archive views, recipient selection, revision-checked
  editing and confirmed sending. Clear sensitive views on session/office change
  and show permission/network failures separately from empty mailboxes. Requires
  the paired correspondence API; no local tests or build were run.
- Directives: add confidential draft editing, grouped server-paged recipient
  selection, structured progress reports and server-authorized read/archive/discard
  actions. Preserve separate tab errors, show progress and read timestamps, warn
  before leaving unsaved forms, and hide an open directive after office/session
  changes. Requires the paired backend migration and API update. Regression cases
  authored; no local tests, analyzer or builds were run by user instruction.

- Directives: send and retain the saved draft revision across issue retries, reject
  requests from an obsolete editor context and discard late office/session responses.
  Interpret offset-qualified reminder times correctly when editing. Requires the
  paired backend revision contract. Regression cases authored; local tests and
  analysis were not run by user instruction.

- Calendar: reconcile overlapping cache ranges without dropping multi-day records, retain other months' device reminders, expose per-item retry/conflict recovery, reject replaced session responses, preserve unsent work during reset, use the site timezone, show source filters and event times, and remove the duplicate notification header. Requires the paired calendar backend changes. Local tests/build/analyze were not run by request; device delivery is not verified.

- HR review: reject stale office-scoped report requests, clear report rows after access loss, retain reload actions on errors, and use server-authorized exit finalization flags.

- HR: edit and cancel independent exit drafts with explicit restoration, display daily/hourly leave histories separately, and load own work reports by selected office with server pagination. Requires paired backend PR #116. Existing HR pages and grants retained; local tests and CI checks not executed.

- Notifications: preserve typed destinations for form runs, directives and exact calendar reminders; native Note detail rechecks access/read state, handles session changes, and supports announcement paging.

- Reuse the notification inbox from HR and employee pages, preserve typed targets,
  use server unread counts and snapshot-based bulk reading, and refresh only on
  the visible page. Session changes clear the inbox and invalidate late responses.
  Requires the matching backend notification endpoints; no local tests were run.

- Align task office-scope regressions with keyset pagination. Preserve LTR isolation
  for authorized assignee display names without exposing raw account identifiers.
- HR: add native shift scheduling and defaults, leave balances/history, attendance review, work report detail/review and non-financial exit inside the personnel dossier. Server-granted visibility; online-only operations.

- Group existing human-resources operations into permission-aware categories with existing document and salary destinations, personal shortcuts, and retained office statistics. No new business capability is enabled by the navigation change.

- Preserve approval comments; clear task data after revoked access; preserve selected office; add terminal workflow archive, directive paging, older history, notification paging/read-all and unsaved task warnings. Local execution intentionally omitted; GitHub CI required.
- Use the signed-in client and active office for existing accounting reports; display complete ledger totals, truncated rows and actual currency; correct dashboard labels and office refresh. No new reports or page redesign.

- Show sample notifications only in demo mode and keep notification filters consistent during refresh.

- Manage persistent salary structure drafts and shared components in the existing
  settings page with server capabilities, search and native lifecycle operations.
  Add initial fixed details, separate compensation sections and revisioned actions;
  retain decimal order amounts and remove confidential salary history from offline
  caches. Add repository/model/cache/widget regressions for CI; no local execution.

- Show protected designated site administrators, render dynamic form permissions
  in the existing profile groups, and disable submission without the server's
  form grant. Fail closed on missing capability providers and authenticated
  preview/load failures; office creation honors the server's explicit authority.
  Preserve inactive selections for explicit revocation without enabling new grants.

- Unify access profiles and user management: search/status/counts, existing preset
  examples and Excel preview/import, protected existing-account linking, system
  account inspection, server pagination, provenance and explicit refresh/revoke/base
  operations with native/specialized confirmation and access history. Preserve the
  existing matrix, modules, personnel cards and account tabs. Remove the obsolete
  role UI/repository/models and accounting setup redirect. Refresh server scope
  capabilities on office changes, route return and app resume. Reject old access
  queue replay, preserve unsent drafts and allow review export from the import screen.
  Requires the paired backend and bench migrate. Tests were not executed.

- Complete scoped HR corrections: independent salary-order controls backed by server permissions, effective-date fixed-pay prefill, grouped salary history, previewed office-only designation replacement, and dossier bottom insets. Clarify that renewal/addendum share the existing Excel contract template.
- Requires the paired `fix/hr-completion` backend for designation replacement preview and effective-date loading. No migration. Local tests/build/analyze intentionally not executed; CI is responsible for validation. Work-report/notification template definitions and approved attendance policy source remain decisions, not new defaults.

- Complete online workflow receipt recovery with secure office-scoped metadata, server-paged lists and cartable filters, published-version management, and workflow Excel import/export through the existing workbook UI. Deploy with the paired workflow backend.

- Unify HR home using server office capabilities and real statistics; require verified registration capability, reuse organization departments and completion criteria, and preserve explicit initial-profile saves. Add whole-range attendance filters, per-metric partial totals, daily self metrics and restoration of scoped pending check-ins from the existing queue. Deploy with the paired backend; no local data migration.

- Unify personnel foundations: office structure permissions, legacy title review, native fixed-pay drafts, central salary templates and HR Excel templates; preserve existing personnel records.


- Route HR attendance to the monthly personnel work directory and reuse dossier details/private portraits. Display server minute totals, partial days, Jalali months and real retry states; preserve offline check-ins and prefill selected dates only in new self-owned request forms.

- Unify cartable cursor loading, scoped server search and independent totals on the existing paging interface; preserve retries and keep workflow decisions out of the offline mutation queue. Requires the paired backend additive paging contract; older servers remain readable.

- یکپارچه‌سازی فرم‌های ایجاد، ویرایش و جابه‌جایی ساختار سازمانی در ویرایشگر موجود؛ استفاده مشترک از منطق انتصاب در چارت و پرونده پرسنلی. سمت‌ها از اطلاعات دفتر دریافت می‌شوند و جایگاه‌های غیرفعال یا پر برای انتصاب جدید فیلتر می‌شوند؛ انتصاب فعلی و سوابق حفظ می‌شوند. نیازمند انتشار همراه بک‌اند؛ بدون Migration.
- بالاترین مقطع از سوابق تحصیلی تکمیل‌شده به دست می‌آید و سطح استاندارد از مقطع انتخابی تعیین می‌شود.
- تنظیمات منابع انسانی وضعیت بیمه‌گران و محدودهٔ تخصیص هر دفتر را نشان می‌دهد. نام بیمه‌گر غیرفعال در سوابق باقی می‌ماند.
- سربرگ کوچک پرونده با عکس ۶۲ در صفحهٔ اصلی، کنترل‌های عکس و نمایش جداگانهٔ عنوان شغلی، جایگاه و محل خدمت حفظ شده است. عنوان‌های قدیمی غیرفارسی برای بازبینی مشخص می‌شوند.
- Preserve workflow operation identifiers across uncertain responses, recover the original result before accepting a changed action, and paginate inbox/sent lists on scroll. Ignore stale company/filter responses, retain rows on next-page errors, and keep server-wide counters. Existing page layout and cards are unchanged.

- Preserve task drafts, supplementary form values and attachment references across validation errors, uploads, reassignment and task refreshes. Use a shared state copy operation without changing the existing screens or API.

- مدیران مجاز می‌توانند از صفحهٔ قراردادهای پرسنلی به مدیریت قالب قرارداد کار دسترسی داشته باشند.

- فهرست نوع ساختار دفتر در نمایشگر باریک بدون سرریز نمایش داده می‌شود.

- تصویر و سربرگ پروندهٔ پرسنلی در نمایشگر باریک و با متن بزرگ‌تر فضای کافی دارند.

## 0.35.0+59

- شمارهٔ پرسنلی مؤثر از شمارهٔ اختصاصی و کد مشترک شخص جدا نمایش داده می‌شود. تعارض هویت مانع استفاده از پیوند قدیمی می‌شود و پاسخ نمایش کامل بانک پس از خروج از پیش‌زمینه کنار گذاشته می‌شود.

- پایگاه دادهٔ محلی صف به نسخهٔ ۳ ارتقا می‌یابد. نوشته‌های قدیمی با شناسه و محدودهٔ معتبر حفظ می‌شوند و موارد ناسازگار برای بازیابی محلی نگهداری می‌شوند. صف ارسال فقط پیش‌نویس‌های دفتر تأییدشدهٔ فعلی را نمایش می‌دهد.

- انتقال و ارتقای داخلی پرسنل از روی چارت با پست مقصد، تاریخ مؤثر و دلیل انجام می‌شود. سابقهٔ انتصاب و جایگاه‌های خالی در چارت دیده می‌شوند.
- تردد آفلاین زمان رخداد و شناسهٔ ثبت را حفظ می‌کند. صفحهٔ حضور وضعیت انتظار برای ارسال، بازبینی و رد را جدا از تردد تأییدشده نشان می‌دهد.
- اطلاعات پرونده برای سوابق تحصیلی، شغلی و تاریخ‌های استخدام تکمیل شد. بیمهٔ اصلی از پوشش‌های تکمیلی جداست و اطلاعات حساس از مسیر آنلاین در دسترس است.
- پرونده وضعیت اعتبار اطلاعات بانکی و حساب پرداخت ثبت‌شده را نشان می‌دهد. دسترسی به شمارهٔ کامل با مجوز و به‌صورت آنلاین انجام می‌شود.
- پرونده تخصیص ساختار حقوق و پیش‌نویس مزایا و کسورات را از HRMS نمایش می‌دهد. کاربر مجاز می‌تواند پیش‌نویس را آنلاین ثبت یا ویرایش و قرارداد یا حکم مجاز را پیوند دهد.

- ثبت پرسنل از روی هویت تأییدشده یا مشخصات شخص جدید، با انتخاب شرکت، شعبه و نوع استخدام. ایجاد یا اتصال حساب کاربری پس از تأیید سرور جداگانه و اختیاری است.
- پروندهٔ پرسنلی بخش‌های هویتی، تماس، خانواده، تحصیلات، سوابق شغلی، استخدام، سازمان، مزایا، بانک و بیمه را در چیدمان فارسی نمایش می‌دهد. بخش‌های مدارک، قراردادها و فعالیت همچنان در دسترس‌اند. شمارهٔ بیمه و عملیات حساس حساب فقط از مسیر آنلاین خوانده یا ذخیره می‌شوند.
- فهرست دفترها سلسله‌مراتب گروه شرکت‌ها و شعب هر شرکت را نشان می‌دهد. ویرایش مجاز سیاست کدگذاری نمونهٔ شماره را نمایش می‌دهد و فقط بر ثبت‌های جدید اثر دارد.
- شناسه‌های شخص، رابطهٔ استخدامی، شرکت، شعبه و حساب از کدهای نمایشی جدا هستند. حافظهٔ پرسنلی و صف همگام‌سازی محدودهٔ سرور، کاربر و شرکت ثبت اولیه را رعایت می‌کنند.

- نمایش کارکنان استاندارد در فهرست پرسنل و جستجو بر اساس شمارهٔ پرسنلی یا کد مشترک شخص.

- Edit permitted person-code policies online from office details or base settings. Manual registration uses the server policy and preserves leading zeroes.

- Show authorized branches and coding policy, support online branch creation, and evict revoked synced offices for the current account.

- Add bulk Excel download, export, preview, draft creation and receipts for general requests and documents. Workbook operations stay online and never enter the offline mutation queue.

- Use the shared form-designer layout for personnel introduction letters while preserving specialized clause storage, publication, issuance and printing.

- Preserve pending template text when saving field settings. Keep server rows authoritative while retaining recoverable device drafts and warning about version conflicts.

- Route HR document template rows and shortcuts to the same specialized designers without duplicate cards.

- فرم جامع شخص و پروندهٔ پرسنلی یک اطلاعات مشترک دارند؛ ذخیره روی نسخهٔ قدیمی رد می‌شود و دریافت دوبارهٔ اطلاعات نوشته‌ها را نگه می‌دارد.
- اطلاعات شغلی پرسنل متصل فقط در پروندهٔ پرسنلی ویرایش می‌شود و مسیرهای منابع انسانی به فرم جامع حذف شد.
- افزودن پرسنل صفحهٔ مستقل دارد؛ تکمیل اطلاعات استخدام، نشانی کامل، تلفن دوم، وب‌سایت و نقش‌های عملیاتی داخل پرونده ثبت می‌شود.
- استان و شهر با جست‌وجو انتخاب می‌شوند و موقعیت محل سکونت اختیاری است.
- فهرست جایگاه‌ها محدود به واحد انتخاب‌شده است و مدیرِ تعیین‌شده از ساختار فقط‌خواندنی است.
- راهنمای فیلدهای تاریخ دیگر تاریخ نمونه نشان نمی‌دهد.
- اطلاعات بانکی: فهرست بانک‌ها، بررسی شبا و کارت، نمایش پوشیده و نمایش کامل با مجوز؛ شماره‌ها در صف آفلاین و حافظهٔ دستگاه ذخیره نمی‌شوند.
- مدارک: دستهٔ آموزشی و گواهینامه‌ها، نوع و تاریخ صدور، پیگیری انقضا و نسخه‌های پیشین؛ ویرایش مشخصات فایل را دوباره بارگذاری نمی‌کند.
- کارت‌های پرونده صفر، ثبت‌نشده، دریافت‌نشده، بدون مجوز و تنظیم‌نشده را جدا نشان می‌دهند.
- تاریخچهٔ تغییرات با زمان و ثبت‌کننده، جست‌وجوی حضور با بازهٔ تاریخ، و هم‌پوشانی و فایل قراردادها در پرونده دیده می‌شود.
- قرارداد بدون نوع ثبت‌شده دیگر «مدت‌معین» نشان داده نمی‌شود و حقوق‌های متعارض مبلغی نشان نمی‌دهند.

## 0.34.1+58

- وقتی نشست ذخیره‌شده دیگر روی سرور وجود ندارد (مثلاً بعد از ریست سرور)، اپ به‌جای خطای اتصال به صفحهٔ ورود می‌رود.

- Keep financial reports unavailable in offline preview through the home shortcut, without removing the signed-in reports route.

- فهرست «درخواست‌های من» از نشانگر پایدار ادامه استفاده می‌کند و جزئیات پیوست‌های خصوصی مجاز را از مسیر دانلود موجود دریافت می‌کند.

- Consolidate secretariat management navigation and allow authorized local preparation of numbering settings while an official period is unavailable.

- Open the organizational module directory directly from the existing Operations destination, with Persian search and live office checks.

- Add read-only template text to the shared Request and Document field editor, using the existing token editor and field drawer.

- Add the native initial salary draft action to the personnel file and use shared Persian labels for standard employment types.

- The shared personnel edit form reopens compound names from their stored parts.
- Distinguish a future salary assignment from a missing assignment or unavailable payroll data.

- Personnel directory: read bounded server pages, share overlapping refreshes, and build cards as they scroll into view. Search, filters and offline snapshots still use the full list.
- پروندهٔ پرسنلی: جداسازی فیش از حقوق توافقی، پیام روشن در نبود اطلاعات قرارداد، انتخاب اولین جایگاه معتبر، و محدودسازی کش به دفتر جاری.

- در معرفی اولیه مدیر کل، نام و نام خانوادگی برای ثبت کافی است و شمارهٔ موبایل اختیاری است.

## 0.34.0+57

- فهرست «درخواست‌های خرید» در تنظیمات پایه فقط‌خواندنی است؛ دکمهٔ «درخواست جدید» حذف شده و درخواست‌های قبلی دیده می‌شوند.
- موبایل، تلفن و تلفن اضطراری در نمایش پروندهٔ پرسنلی و «اطلاعات من» با رقم فارسی دیده می‌شوند.
- «فرم‌های قابل ثبت»: فهرست خالیِ معتبر و پاسخ ناسازگار سرور با خطای ارتباط یا رد دسترسی اشتباه گرفته نمی‌شوند.
- «درخواست‌های من» فقط درخواست‌ها را نمایش می‌دهد؛ ثبت جدید کارت اول فهرست است و پاسخ نامعتبر سرور به‌عنوان فهرست خالی ذخیره یا نمایش داده نمی‌شود.
- Purchase and supply requests can no longer be created from the request picker, the generic form or the list pages; existing requests stay viewable.
- The employee's own documents view hides financial documents again, and the employment type is shown in Persian.
- پروندهٔ پرسنلی در حالت سازگاری و خواندن پاسخ قدیمی نیز کد مشترک شخص را جدا از شناسهٔ فنی پرسنل نمایش می‌دهد.

- پروندهٔ پرسنلی: نمایش مشترک برای پرونده‌های کامل و ناقص، وضعیت مستقل همکاری، ویرایش از سربرگ هر بخش و امکان مدیریت عکس بر اساس مجوز.

- تب «سوابق» و چاپ درخواست، اقدام‌هایی مثل دریافت از صف، واگذاری و ارجاع تأخیری را به فارسی نشان می‌دهند.
- «کارهای من»: با تغییر دفتر، اطلاعات دفتر قبلی پاک و اطلاعات دفتر جدید بارگذاری می‌شود.

- وضعیت و بررسی هویت مشترک به مدیریت اشخاص اضافه شد. سازمان بالادستی دفتر جدید از شناسهٔ معتبر سرور انتخاب می‌شود.

- ثبت شخص حقیقی از فرم موجود با شناسهٔ پایدار درخواست انجام می‌شود. کد پرسنلی در پرونده و پیش‌نمایش گواهی از هویت مشترک می‌آید و شناسهٔ فنی پرسنل به‌عنوان کد نمایش داده نمی‌شود.

- لیست پرسنل: کارت‌های ثبت‌شده با نام و نام خانوادگی هم پروندهٔ چهار‌تب را باز می‌کنند؛ فرم تکمیل از داخل پرونده در دسترس است.
- پروندهٔ پرسنلی: وضعیت پروندهٔ در انتظار تکمیل، راهنمای برش عکس و برداشتن عکس فعلی با تأیید کاربر مجاز.

- دبیرخانه: نمایش آفلاین آخرین فهرست مجاز دفتر و نگهداری ایجاد دبیرخانه در صف همان حساب و دفتر تا دریافت تأیید سرور. انتخاب مسئول، شماره‌گذاری و عملیات رسمی همچنان برخط هستند.

- Offline sync: validate server acknowledgements before marking operations sent, keep ambiguous results out of automatic retries, and ignore stale results after the account or office changes.
- Refresh the workflow list after returning from creation only while the original page is still mounted.

- کارتابل من و «نیازمند اقدام من»: فهرست و شمارنده‌ها به‌طور پیش‌فرض برای دفتر فعال بارگذاری می‌شوند؛ وقتی کاربر به بیش از یک دفتر دسترسی دارد، انتخابگر کوچک دفتر در هدر صفحه ظاهر می‌شود و گزینهٔ «همه دفاتر مجاز» کل دفاتر مجاز را پوشش می‌دهد. تعویض دفتر فهرست، شمارنده‌ها و فیلترها را با هم تازه می‌کند و داده‌های دفتر قبلی را پاک می‌کند.
- شمارش وظایف باز: کارت خانه، شمارندهٔ «نیازمند اقدام من» و کارتابل از یک قاعدهٔ مشترک سرور (همان `meta.total` کارتابل و `my_open_tasks` خانه) می‌خوانند تا برای یک دفتر، همه یک عدد را نشان دهند.
- نظرات درخواست: اگر سرور افزودن نظر را رد کند (نمایشگر MASKED یا NONE)، پیام رد فارسی از مسیر مشترک خطا نمایش داده می‌شود و فهرست خالیِ گمراه‌کننده نشان داده نمی‌شود؛ نمایشگر NONE حالت «دسترسی محدود است» می‌بیند.

## 0.33.1+56

- تاریخچهٔ اقدامات در جزئیات کار: هر رویداد به‌جای نشانی ایمیل یا شناسهٔ خام، نام کامل انجام‌دهنده را نشان می‌دهد و تغییرات هر فیلد به‌شکل «برچسب: مقدار قبلی ← مقدار جدید» زیر رویداد دیده می‌شود (با سرورهای قدیمی که این کلیدها را نمی‌فرستند، همان نمایش قبلی حفظ می‌شود).
- مقادیر پیوست در جزئیات کار (سند مرتبط و مشخصات تحویل): فیلدهای پیوست و تصویر به‌جای مسیر خام `/private/files/...` با نام فایل نمایش داده می‌شوند؛ سایر انواع فیلد بدون تغییر می‌مانند.

## 0.33.0+55

- فهرست درخواست‌ها: حالت خطا به الگوی مشترک «آیکون + متن + تلاش دوباره» یکسان شد (خطای دسترسی دکمهٔ تلاش دوباره ندارد).

- فهرست پرسنل: خطای دریافت (به‌ویژه «دسترسی ندارید») دیگر به‌شکل فهرست خالی دیده نمی‌شود؛ حالت خطای مشترک با آیکون، دلیل و دکمهٔ «تلاش دوباره» نمایش داده می‌شود (خطای دسترسی دکمهٔ تلاش دوباره ندارد).

- خطاهای اعتبارسنجی (۴۱۷): دلیل واقعی سرور به‌جای جملهٔ عمومی «اطلاعات واردشده را بررسی کنید.» نمایش داده می‌شود؛ بنابراین تعویض دفتر فعال و گام «فرم درخواست» سازندهٔ نوع درخواست دیگر بی‌توضیح شکست نمی‌خورند.
- نمایش فارسی منطقه زمانی: منطقه زمانی در تقویم و تنظیمات مرحلهٔ انتظار گردش‌کار به‌جای شناسه‌های انگلیسی IANA (مثل `Asia/Tehran` یا `America/New_York`) به‌صورت نام فارسی با اختلاف ساعت هماهنگ جهانی پویا بر پایه تاریخ و ارقام فارسی (مانند «تهران (UTC+۳:۳۰)» و «نیویورک (UTC-۴:۰۰)» در تابستان) نمایش داده می‌شود؛ شناسه‌های ناشناخته با حفظ اختلاف ساعت به‌شکل «منطقه زمانی نامشخص (UTC+...)» نمایش داده می‌شوند.
- کارتابل: دکمهٔ «تأیید» (و «تأیید بررسی»/«ثبت») پیش از ثبت، دیالوگ تأیید می‌بازد تا یک لمس تصادفی درخواست را تأیید نکند؛ «رد» و «بازگشت» که دلیل الزامی دارند بدون تغییر می‌مانند.

- سازندهٔ نوع درخواست: گام «دسترسی» (نقش‌های مجاز به ثبت) برای انواع کاربری برگشت و در پایان فرم ذخیره می‌شود؛ قالب‌های سیستمی که قفل‌اند همچنان سه‌گام می‌مانند.

- نمایش پیوست: در فرم‌های فقط‌خواندنی (مثل «درخواست یا سند ارسال‌شده» در کارتابل) پیوست با نام فایل نشان داده می‌شود، نه مسیر خام `/private/files/...`.
- تکرارهای ناوبری و کنترل‌های تکراری: دکمهٔ شناور «درخواست جدید» از فهرست «درخواست‌های من» حذف شد تا «ایجاد» (دکمهٔ وسط نوار پایین) تنها راه ثبت درخواست باشد؛ «انصراف درخواست» دیگر در منوی ⋮ تکرار نمی‌شود و فقط در نوار پایین صفحهٔ جزئیات است؛ و در صفحهٔ تقویم، لینک «بازگشت به خانه» و عنوان تکراری «تقویم من» برداشته شدند (عنوان و دکمهٔ بازگشت فقط در هدر است).

- پنل کارمند: تکرارهای ناوبری برداشته شد. ردیف «کارتابل» از تب «بیشتر» حذف شد (کارتابل فقط در نوار پایین است)، برچسب تب «عملیات» به «درخواست‌ها» تغییر کرد تا با عنوان صفحهٔ «درخواست‌های من» یکی شود، و دو ردیف هم‌نام «اعلان‌ها» و «اطلاعیه‌ها» به «اعلان‌های من» و «اطلاعیه‌های سازمان» روشن شدند.
- ظاهر: دکمهٔ «رد» در کارتابل و جزئیات کار حاشیه‌دار و هشدارگونه شد تا از «تأیید» و «بازگشت» (پررنگ) متمایز دیده شود. دکمهٔ بازگشت هدر به ۴۸×۴۸ و زیرعنوان هدر به ۱۲ پیکسل بزرگ‌تر شد. شناسه‌های لاتین (شمارهٔ درخواست، شناسهٔ گردش و کد فرایند) به‌شکل چیپ کوچک چپ‌به‌راست و ثانویه نمایش داده می‌شوند و کدهای `SYS-` دیگر زیر عنوان فرایند دیده نمی‌شوند.
- کاشی‌ها: کاشی‌های ماژول و خدمات (داشبورد، حسابداری، گزارش‌ها، منابع انسانی) یک رنگ پایه دارند و روزهای تقویم فقط برای وضعیت رنگ می‌گیرند (امروز، تعطیل، عقب‌افتاده، انتخاب‌شده)؛ مورد غیرفعال خاکستری می‌ماند.
- خانه و دفترها: نوار پایینِ بی‌کار صفحهٔ «دفترهای من» (خانه/منوها/گزارش‌ها) که با لمس، پیام گمراه‌کنندهٔ «این قابلیت هنوز به سرور متصل نشده است» می‌داد، حذف شد؛ کاشی‌ها و دکمه‌های در انتظار در داشبورد و حسابداری با برچسب کوچک مشترک «به‌زودی» و به‌صورت غیرفعال نمایش داده می‌شوند.
- کارتابل من: گردش‌هایی که با پایان «توقف» به‌پایان رسیده‌اند (وضعیت ناموفق با نتیجهٔ توقف) اکنون «متوقف شد» نشان می‌دهند، نه «ناموفق»؛ همان قاعده‌ای که صفحات جزئیات درخواست از آن پیروی می‌کنند.

- تاریخچهٔ اقدامات در جزئیات کار: دو رویداد سروری «یادداشت» و «ایجاد سند خروجی» به‌جای نام انگلیسی، برچسب فارسی می‌گیرند.

- قالب‌ساز معرفی‌نامه، گواهی اشتغال، حکم استخدام و حکم تغییر حقوق: فیلدهای درج‌شده در متن بند به‌صورت برچسب آبی فارسی در محل نشانگر دیده می‌شوند (مثل قالب قرارداد) و متن ذخیره‌شده همان `{{کلید}}` قبلی می‌ماند؛ کلید ناشناخته بدون تغییر نگه داشته می‌شود و با عنوان «فیلد ناشناخته» نمایش داده می‌شود. در حکم استخدام و حکم تغییر حقوق انتخاب فیلد اکنون `{{کلید}}` درج می‌کند (فیلدهای بدون کلید سرور و متن‌های قدیمی `[برچسب]` بدون تغییر می‌مانند). سرریز ۱۱ پیکسلی سربرگ «بندهای متن گواهی» در عرض ۳۲۰ هم رفع شد.

- طراح گردش‌کار: هنگام اتصال از یک مرحلهٔ شرط، به‌جای نوشتن نام مسیر، خروجی شرط را انتخاب می‌کنید («شرط برقرار است» یا «شرط برقرار نیست»)؛ خروجی‌ای که قبلا‌ً به مرحله‌ای متصل شده غیرفعال می‌شود و در صورت رد شدن، دلیل سرور به‌جای پیام عمومی نمایش داده می‌شود.
- Secretariat phase 5.4: replace the numbering placeholder with authorized period settings, live non-consuming previews and numbering history.

- Secretariat phase 5.3: show register details and history, edit with review of concurrent changes, and preserve list filters after a successful edit.

- Secretariat phase 5.2: open the real register creation form from both directory actions, preserve manual codes, and refresh server counts after confirmed creation.

- Add the Secretariat register list, status and type filters, and read-only destinations for the next phases.

- Add Secretariat coverage settings and history, with a shared searchable Department picker.

- Add secretariat member lists, multi-person registration, and membership history without changing access grants.

- Secretariat phase 4.1: edit name, primary contact and status, with confirmation, conflict review and refreshed details and counts.

- Secretariat phase 3: open read-only details from the directory and show permission-aware entry points for later management phases.

- Secretariat phase 2: add the current-office creation form, with selective department coverage and an optional employee contact. Refresh the directory after confirmed online creation.
- Secretariat phase 1: add a current-office directory under Settings, with office-scoped counts, status filters and full-width search. The detail page remains deferred.

- پرونده پرسنلی: سربرگ مشترک چهار تب، نمای کلی شش‌کارتی از داده‌های موجود، و برش عکس پیش از تأیید ذخیره. مسیر قدیمی تنظیم حساب و دسترسی از فهرست پرسنل برداشته شد و راه‌های ارتباطی و نشانی در فرم ایجاد در دسترس‌اند.

- ایجاد پرسنل: ترتیب و محتوای فیلدها مطابق مرجع فرم ثبت، بدون تغییر استایل یا فرم ویرایش.

- پرسنل: ثبت اولیه بدون اطلاعات استخدامی، فاصله و برچسب خواناتر فیلدها، انتخاب سمت از چارت دفتر و حذف پیوند پرسنل نمونه و نوار ناوبری فهرست.

- ساختار سازمانی: نمای درختی و مرحله‌ای برای واحدها و جایگاه‌ها در منوی مدیریت؛ حذف صفحه و ورودی‌های گزارش تصویری چارت.

- ساختار سازمانی: مرور تعاملی و فقط‌خواندنی چارت قبل از تأیید قالب، هماهنگ‌سازی پذیرش زیرواحد و انتخاب شاخه‌ای واحد و جایگاه بالادستی.

- مدیریت دسترسی: رنگ‌بندی کارت‌های کاربران و پروفایل، حذف پروفایل بلااستفاده و ارسال دعوت حساب جدید به راه تماس ثبت‌شده در پرونده پرسنلی.

## 0.32.0+54

- گردش‌کار: هنگام ثبت تصمیم روی یک تسک، یک شناسهٔ یکتا (request_id) همراه با درخواست ارسال می‌شود تا در صورت قطع شبکه یا قطع پاسخ و تلاش دوبارهٔ همان تصمیم، سرور نتیجهٔ قبلی را تکرار کند و تصمیم تکراری ثبت نشود. تصمیم جدید روی تسک دیگر یا تلاش تازه پس از پاسخ قطعی سرور، شناسهٔ جدید می‌گیرد.

- گردش‌کار: در صفحهٔ جزئیات گردش، نوع سند مرتبط (doctype) به‌جای نام انگلیسی، با برچسب فارسی مشترک نمایش داده می‌شود و شناسهٔ فنی سند (referenceName) همچنان کنار آن باقی می‌ماند؛ برای نوع سند ناشناخته، نام خام سرور نمایش داده می‌شود.

- گردش‌کار: در کارت تسکِ «دریافتی من»، به‌جای شناسهٔ فنی گردش (مثل `WFI-...`)، موضوع گردش نمایش داده می‌شود و شناسهٔ فنی در tooltip باقی می‌ماند تا در صورت نبود موضوع، همان شناسه نمایش داده شود.

- گردش‌کار: وضعیت «ناموفق» (Failed) در فهرست «ارسال‌شده‌های من» دیگر به‌صورت انگلیسی نمایش داده نمی‌شود و با برچسب فارسی «ناموفق» (هم‌راستا با صفحهٔ جزئیات) نمایش داده می‌شود.

- پیش‌نمایش آفلاین فرایندساز: قوانین اتصال مسیرها با بک‌اند هم‌راستا شد؛ اتصال از مرحلهٔ پایان، اتصال از شرط بدون نتیجهٔ بولی، اتصال به مرحلهٔ شروع و مسیر تکراری با همان عمل از یک مرحله با همان پیام‌های فارسی سرور رد می‌شوند.

- Refine the existing shared party form: separate identity/employment/finance/bank sections, native option pickers, checksum validation, caret-aware amount input and reuse of an existing office party. Remove only the old personnel-form role shortcut; retain other callers. Warn before discarding edits. Keep global floating-detail codes, multiple details per party and shared-login/HR membership unchanged. Opening balances remain read-only here pending an authoritative accounting document/period path. No tests run for this delivery.
- Consolidate the existing personal home/calendar: office-scoped inbox summary, centered seven-day view, maintained Jalali conversion and device reminder delivery. No production deployment; iOS native project/approved logo asset and real-device notification verification remain outstanding.

- Replace the settings roles tile with office-bound access profiles; keep user management separate. Account creation uses existing personnel with no profile picker. Account Access tab previews optional template rights and saves explicit copies. Unsupported server permission rows are not invented; legacy companyless profiles stay read-only. This local change is not deployed; see backend access-profile limitations before release.

- ورود پس از لاگین به همان «دفترهای من» هدایت می‌شود؛ فهرست و انتخاب دفتر با دامنهٔ مجاز سرور هماهنگ و ساخت دفتر جدید از همین صفحه بازخوانی می‌شود. محدودیت ورود ارقام هویت و موبایل اضافه و تلفن ثابت از موبایل جدا شده است. نیازمند بکند هم‌قرارداد و مهاجرت فیلد اختیاری تلفن ثابت؛ پروفایل‌های دسترسی تغییر نکرده‌اند.

- ویرایش فرم درخواست: شناسهٔ فرم هنگام دریافت فهرست گردش‌ها ارسال می‌شود تا گردش‌های وابسته به فرم مبدأ دیگر قابل انتخاب نباشند. انتشار و همگام‌سازی نسخه در بکند هم‌قرارداد انجام می‌شود؛ ظاهر و الگوهای آماده تغییر نکرده‌اند.

- فرم درخواست: نحوهٔ اتصال گردش‌کار در مشخصات فرم قابل انتخاب است؛ انتخاب گردش مشخص صریح ذخیره می‌شود و تنظیمات قدیمی بدون تغییر خودکار باقی می‌مانند. برای حالت «فقط ثبت فرم» محدودیت نبود سیاست معتبرِ بی‌نیازی از تأیید توضیح داده می‌شود. نیازمند بکند هم‌قرارداد؛ الگوهای منابع انسانی تغییر نکرده‌اند.

## 0.31.1+53

- گردش‌کار: در تنظیمات مرحله (هر دو صفحهٔ اصلی و جایگزین)، گزینهٔ «ویرایش محدود» (Limited Edit) دیگر برای انتخاب جدید ارائه نمی‌شود و مراحل قدیمی ذخیره‌شده با این مقدار دیگر به «مشاهده و ثبت اقدام» تبدیل نمی‌شوند؛ مقدار ذخیره‌شده دست‌نخورده باقی می‌ماند، هیچ گزینه‌ای انتخاب نمی‌شود و یک خط یادداشت فارسی می‌گوید «این مرحله تنظیم قدیمی «ویرایش محدود» دارد و تا انتخاب شما تغییر نمی‌کند.». ذخیرهٔ سایر تنظیمات مقدار قدیمی را بدون تغییر برمی‌گرداند و کلید `document_access_changed` فقط وقتی ارسال می‌شود که کاربر صریحاً یکی از دو گزینهٔ موجود را انتخاب کرده باشد.
- گردش‌کار: در صفحهٔ جزئیات کار، ویرایش‌پذیری درخواستی که از کار باز می‌شود فقط بر اساس پرچم `can_edit` سرور (فقط درخواست‌کننده، در حین اجرا و پیش از اقدام) تعیین می‌شود، نه بر اساس سطح دسترسی مرحله (`document_access` است «فقط مشاهده» باشد یا نه).

## 0.31.0+52

- گردش‌کار: در تنظیمات مرحلهٔ تأیید، وقتی مسئول تأیید می‌تواند چند نفر باشد (یک نقش، یک واحد سازمانی یا چند فرد)، «حالت رأی‌گیری» با سه گزینهٔ «هر یک از تأییدکنندگان»، «همهٔ تأییدکنندگان» و «اکثریت تأییدکنندگان» نمایش داده می‌شود و در کلید `approval_mode` ذخیره می‌گردد. برای مرحله‌ای با یک تأییدکنندهٔ واحد این بخش پنهان می‌ماند؛ مقدار ذخیره‌شده حفظ می‌شود و در نبود مقدار، «همهٔ تأییدکنندگان» (همان رفتار پیش‌فرض سرور) نمایش داده می‌شود. متن فعالیت تأییدِ جزئی که سرور ثبت می‌کند (مثلا «تأیید ثبت شد؛ برای ادامهٔ مرحله ۱ تأیید دیگر لازم است») در خط زمان بدون تغییر نمایش داده می‌شود.
- گردش‌کار: کلیدها و برچسب‌های فارسی ماژول‌ها در همهٔ لایه‌ها (فرم ایجاد/ویرایش گردش‌کار، انتخابگر ماژول، انتخاب منبع فرم مرحله، الگوهای سند، انواع درخواست و پیش‌نمایش آفلاین) روی یک واژگان مشترک منسجم شدند (مالی، خرید، فروش، انبار، منابع انسانی، خدمات اداری، IT و تجهیزات). کلیدهای قدیمی سرور (Accounting، Sales، Inventory، Support) هنگام خواندن به کلید منسجم خود نگاشت می‌شوند تا گردش‌کارهای ذخیره‌شدهٔ قبلی درست بار شوند و فقط کلید منسجم به سرور ارسال می‌شود.
- گردش‌کار: در تنظیمات مرحلهٔ اقدام کاربر و تأیید، وقتی «مهلت دارد» فعال است، فیلد «یادآوری چند دقیقه قبل از سررسید»، انتخاب نقش‌های تشدید هنگام انقضا و کلید «ارجاع خودکار پس از سررسید» اضافه شد و مقادیر آن‌ها در کلیدهای موجود `reminder_before_minutes`، `escalation_roles` و `reassign_on_overdue` ذخیره می‌شوند. ارجاع خودکار بدون انتخاب حداقل یک نقش تشدید با پیام فارسی متوقف می‌شود.
- گردش‌کار: گزینهٔ «مشاهده و ویرایش مجاز» (Limited Edit) از تنظیمات دسترسی به سند اصلی حذف شد، چون سرور قراردادی برای فیلدهای قابل ویرایش در این حالت ندارد و رفتار آن در عمل با ویرایش کامل یکسان بود. مراحل قدیمی ذخیره‌شده با این مقدار اکنون به‌صورت «مشاهده و ثبت اقدام» (Edit) نمایش و ذخیره می‌شوند تا رفتار واقعی (قابل ویرایش بودن) حفظ شود.
- گردش‌کار: در فرم ایجاد گردش‌کار، فیلد «نوع سند گردش کار» اضافه شد تا طراح سند هدف را از میان اسنادی که سرور برای ماژول انتخاب‌شده برمی‌گرداند (به‌علاوهٔ درخواست عمومی گردش‌کار) انتخاب کند؛ پیش‌تر این مقدار به‌صورت پنهان روی «درخواست گردش‌کار» قفل بود. با تغییر ماژول، اگر سند انتخاب‌شده در ماژول جدید موجود نباشد به درخواست عمومی بازمی‌گردد و ذخیرهٔ سندی که ماژول آن را ارائه نمی‌دهد با پیام فارسی مسدود می‌شود.
- گردش‌کار: در بوم طراحی، اکنون می‌توان با کشیدن دستگیرهٔ اتصال روی یک گره به گرهٔ دیگر، یک مسیر (ترنزیشن) جدید ساخت؛ نام مسیر در یک جعبهٔ گفت‌وگو پرسیده می‌شود و مسیر از طریق همان فراخوان ذخیرهٔ مسیر (`connect_workflow_stages`) با همان اعتبارسنجی سرور ثبت می‌شود.
- گردش‌کار: حذف گردش‌کار از فهرست اکنون از طریق متد اختصاصی سرور `delete_workflow` انجام می‌شود تا بررسی‌های نقشی، شرکت و وابستگی اجرا شوند و پیام خطای فارسی سرور (مثلاً وابستگی مراحل) به‌جای خطای خام فریمورک نمایش داده شود.
- گردش‌کار: در فرم ایجاد گردش‌کار، فیلد مستقل «ماژول گردش کار» اضافه شد تا طراح ماژول را مستقیماً انتخاب کند؛ پیش‌تر ماژول فقط با انتخاب فرم به‌طور پنهان تعیین می‌شد و در نبود انتخاب، روی اولین ماژول سرور قفل می‌ماند.
- گردش‌کار: در تنظیمات مرحلهٔ اقدام کاربر، اگر فرم نتیجه دارای هر فیلد پیوست (فایل/تصویر/امضا) باشد و «امکان افزودن پیوست» خاموش باشد، ذخیره با پیام فارسی متوقف می‌شود تا با خطای سرور در زمان اجرا روبه‌رو نشود.
- گردش‌کار: چک‌باکس «استثناء برای مدیر مجاز» در تنظیمات اضافی شروع، اکنون بلافاصله با تیک زدن ذخیره می‌شود؛ دکمهٔ پنهان «تأیید تنظیمات اضافی» حذف شد و تغییرات دیگر با بستن آکاردئون از بین نمی‌رود.
- گردش‌کار: در منوی انتخاب مقصد مسیرها، نوع مرحله و شمارهٔ گام کنار عنوان نمایش داده می‌شود (مثلاً «ثبت درخواست (اقدام کاربر · گام ۲)») تا مراحل همنام قابل تمایز باشند.
- گردش‌کار: فیلد غیرفعال «علت شروع گردش کار» از صفحهٔ طراح حذف و به‌جای آن یک یادداشت توضیحی گذاشته شد؛ علت شروع فقط در زمان شروع واقعی ثبت می‌شود.
- گردش‌کار: کارتابل من خلاصهٔ گردش‌های دریافتی را در یک فراخوانی گروهی (تا ۱۰۰ مورد در هر بار) دریافت می‌کند به‌جای یک درخواست جداگانه برای هر گردش؛ سرورهای قدیمی بدون این روش به‌صورت خودکار به حالت قبلی برمی‌گردند و گردش‌های غیرقابل‌دسترسی صفحه را خراب نمی‌کنند.

- CI: توضیح نسخهٔ پین‌شدهٔ Flutter در گردش‌کار اصلاح شد؛ پین روی نسخهٔ آزموده‌شدهٔ 3.47.1 می‌ماند و تفاوت با نسخهٔ جدیدتر SDK محلی (پچ 3.47.7) به‌صورت صریح مستند می‌شود.

- گردش‌کار: در تنظیمات انتظار، وقتی نوع انتظار «تاریخ فرم» با فیلد تاریخ انتخاب می‌شود، ساعت ادامهٔ فرایند به‌صورت پیش‌فرض ۰۹:۰۰ پر می‌شود تا کاربر با فیلد خالی مسدودکننده روبه‌رو نگردد.

- گردش‌کار: نمونهٔ آزمایشی فیلدهای چندانتخابی (MultiSelect) در آزمایش شرط همیشه به‌صورت فهرست شناسه‌ها به سرور ارسال می‌شود، نه رشتهٔ کاما‌دار.

- گردش‌کار: قاعدهٔ اعتبارسنجی عنوان مرحله در فرم‌های پایان و شرط با فرم انتظار یکسان شد (بین ۳ تا ۱۴۰ نویسه) تا پیام‌های متفاوت برای یک فیلد مشترک دیده نشود.

- گردش‌کار: در بوم طراحی، جابه‌جایی یک گره دیگر نمی‌تواند آن را روی گرهٔ دیگر رها کند؛ گره در مرز هم‌پوشانی می‌ایستد تا گرهٔ زیرین پنهان و نامرئی نشود.

- گردش‌کار: زمانی که وضعیت فرایند Failed و نتیجهٔ پایان Stopped باشد، برچسب وضعیت به «متوقف شد» با رنگ خنثی (muted) تبدیل می‌شود و دیگر به عنوان خطای سیستم («نیازمند بررسی» یا «ناموفق») نمایش داده نمی‌شود. سرورهای قدیمی بدون تغییر رفتار باقی می‌مانند.
- گردش‌کار: برچسب‌های فارسی اقدامات مرحلهٔ انتظار (`Wait Scheduled`, `Wait Rescheduled`, `Wait Completed`, `Wait Cancelled`, `Wait Failed`) به تاریخچهٔ درخواست و چاپ PDF اضافه شد؛ لغو انتظار (`Wait Cancelled`) در سوابق به‌درستی به‌عنوان مرحلهٔ موفق نمایش داده نمی‌شود.
- CI: نسخهٔ Flutter برای آزمون‌ها و آزمون‌های تصویری روی نسخهٔ آزموده‌شدهٔ 3.47.1 ثابت شد تا ارتقای خودکار SDK باعث شکست تحلیل کد نشود. قواعد تحلیل و کنترل هشدارها بدون تغییر باقی ماندند.

- سازمان: شناسهٔ خالی واحد برای جایگاه ریشه هنگام ذخیره صریحاً حفظ می‌شود. فرم‌های درون‌صفحهٔ مدیرعامل و مسیر ورود به مدیریت واحد با آزمون‌های ظرفیت و سوابق بررسی شدند. اعتبارسنجی مقصدهای تأیید اکنون از آخرین نمودار دریافت‌شده استفاده می‌کند؛ قابلیت‌های جدید مین و تنظیمات قبلی شرط هم‌زمان حفظ شدند.

- Preserve the approved End-stage layout and four outcomes; block invalid stored results instead of silently selecting success, align title validation with the server, and retain the server's save error. Paired backend End audit records outcome/message and keeps stopped executions distinct from cancellations. No form-builder or canvas redesign.

- انتظار و زمان‌بندی: فرم موبایلی RTL با سه حالت انتظار، تاریخ شمسی موجود، تنظیمات تکمیلی درون‌صفحه، خطای کنار فیلد و خلاصهٔ زمان‌بندی. انتخاب مقصد جداگانه ندارد؛ اتصال نمودار حفظ می‌شود. پیش‌نویس فقط روی دستگاه است و ذخیرهٔ نهایی نیاز به تأیید سرور دارد. بک‌اند هماهنگ و مهاجرت پایگاه داده لازم است.

- اقدام خودکار: کارت‌بندی مشخصات، عملیات و نتیجه؛ نمایش علت نبود تنظیمات، ورودی‌های عددی جدید، گیرندگان واقعی و عنوان/متغیرهای اعلان؛ ذخیرهٔ معتبر فقط با تأیید پاسخ سرور. فاصلهٔ تلاش مجدد برای صفر تلاش پنهان است. پیش‌نویس دستگاه اجرای واقعی نیست.
- زنجیر کنار شکل و کشوی قدیمی اتصال حذف شدند. زنجیر روی مسیر فقط «افزودن مرحله / حذف مسیر» دارد؛ فرم موجود قبل از نمایش شکل باز می‌شود، انصراف بازگردانی محافظت‌شده دارد و حذف با خلاصه و تأیید سرور انجام می‌شود. داده‌ها و شکل‌های قبلی حفظ می‌شوند؛ بک‌اند هماهنگ لازم است.

- Approval destination sheets reload the current workflow nodes, retain stable IDs across title changes, block stale selections before saving, and offer search for longer lists. Existing sheet/card styling is unchanged; no canvas changes.

- شرط و مسیر: ورودی مقدار از متادیتای واقعی فیلد (گزینه‌ها، مرجع، بله/خیر، تاریخ‌وساعت و چندانتخابی) ساخته می‌شود. خطا داخل کارت مربوط نمایش داده شده و به اولین خطا پیمایش می‌شود. کارت آزمایش به API امن موجود متصل شد؛ درست، نادرست و خطا جدا هستند و ورودی‌ها در خطا حفظ می‌شوند. چیدمان نمودار و اتصال‌ها تغییر نکرده‌اند؛ نیازمند بک‌اند هماهنگ است.

- تنظیمات تأیید یا رد: سه کشوی مقصد با کارت‌های یکسان و رنگ تصمیم هماهنگ شدند؛ مقصد اصلاح فقط از مراحل قبلی معتبر انتخاب می‌شود. دو سوییچ ثابت حذف و گزینهٔ قابل‌تغییر با عنوان «الزام توضیح هنگام تأیید» حفظ شد. طراح، خطوط و منطق اجرای اصلاح تغییر نکرده‌اند.

- اتصال فرم شروع به چند گردش‌کار: انتخاب فرم مشترک حفظ می‌شود؛ پیش‌فرض و مسیر مشروط از همان قواعد نمودار استفاده می‌کنند. ایجاد گردش‌کار همراه تنظیمات شروع اتمیک و پس از بررسی سرور است؛ خطا انتخاب فرم را پاک یا به شروع دستی تبدیل نمی‌کند. نیازمند بک‌اند هماهنگ؛ سوابق و پیش‌نویس‌های قبلی بازنویسی نمی‌شوند.
- طراحی گردش‌کار: منوی چرخ‌دنده اکنون تنظیمات، بررسی اعتبار و اجرای آزمایشی بدون اثر جانبی را باز می‌کند. خطای اعتبارسنجی هر دو برگه با دلیل فارسی سرور نمایش داده می‌شود، نتیجهٔ «توقف» فارسی است و چیدمان در عرض‌های ۳۲۰، ۳۹۰ و ۴۳۰ پیکسل آزموده شده است. نیازمند بک‌اند دارای `workflow.validate_workflow` و `workflow.simulate_workflow`؛ مهاجرت داده ندارد.

- گردش‌کار: پیش از ذخیرهٔ تنظیمات مرحله، مقصدهای مسیرهای خروجی اعتبارسنجی می‌شوند و در صورت مشکل با پیام فارسی ذخیره متوقف می‌شود: بازگشت برای اصلاح به پایان فرایند یا مرحلهٔ انتظار، مقصد حذف‌شده، اتصال مرحله به خودش یا به مرحلهٔ شروع، و حلقهٔ مسیر اصلی بدون خروج به پایان.
- گردش‌کارهای سیستمی: از فهرست گردش‌کارها و از صفحهٔ طراحی، برای الگوی سیستمی گزینهٔ «ایجاد کپی مستقل» اضافه شد؛ با انتخاب عنوان، کپی پیش‌نویس ساخته و طراحِ همان کپی باز می‌شود. الگوی سیستمی دست‌نخورده می‌ماند و کپی تا فعال‌سازی صریح روی درخواست‌ها اعمال نمی‌شود. اگر سرور ویرایش را با «ابتدا یک کپی مستقل از الگوی سیستمی بسازید.» رد کند، همان پیام دکمهٔ «ایجاد کپی مستقل» دارد.
- گردش‌کار: در پیش‌نمایش آفلاین، بنر طراح دیگر «روی سرور ذخیره شده است» نمی‌گوید و به‌جای آن «روی دستگاه ذخیره شد؛ همگام‌سازی با سرور تأیید نشده است» نمایش می‌دهد.
- گردش‌کار: بازگشت از طراح (از منوی «طراحی مراحل» یا «مشاهده مراحل») فهرست گردش‌کارها را تازه می‌کند تا وضعیت پیش‌نویس به‌روز باشد.
- فرم تکمیلی تأیید: در کار تأییدکننده، فرم تکمیلی مرحله (فرم واقعی ASOUD) در کارت جداگانه با عنوان و یادداشت «اطلاعات تکمیلی؛ جدا از تصمیم تأیید یا رد ثبت می‌شود.» نمایش داده می‌شود؛ مقادیر آن با ذخیرهٔ پیش‌نویس، تأیید و رد/بازگشت (در صورت پر بودن) به‌عنوان `supplementary_values` ارسال می‌شود و پیام خطای اعتبارسنجی سرور به‌صورت فارسی نمایش داده می‌شود. کار تمام‌شده مقادیر را فقط‌خواندانه نشان می‌دهد و فرم‌های درون‌خطی قدیمی بدون تغییر کار می‌کنند.
- نقش‌های بدون نقش پایه: صفحهٔ جزئیات به‌جای خطای پیش‌نمایش، کارت «این نقش نقش پایه ندارد.» را نشان می‌دهد و برای مدیر دکمهٔ «دسترسی‌های این نقش» (ویرایشگر اختصاصی نقش) دارد؛ در برگهٔ نقش، سطر مجوزها بر اساس وضعیت تکمیل «دسترسی‌های اختصاصی نقش»، «بدون مجوز» یا «بدون نقش پایه» نمایش داده می‌شود و «تکمیل مجوزها» مستقیم ویرایشگر اختصاصی نقش را باز می‌کند.
- مشاهده و تکمیل نقش‌ها: با لمس هر نقش، برگهٔ خلاصهٔ نقش (توضیح، دسته، وضعیت، تعداد کاربر و خلاصهٔ مجوزها) با عملیات مجاز باز می‌شود؛ نقش‌های سیستمی نشان «نقش سیستمی» دارند و ویرایش مشخصات فقط برای مدیر و نقش‌های غیرسیستمی نمایش داده می‌شود.
- فرم نقش: دکمهٔ «دسته جدید» کنار انتخاب دسته، دستهٔ تازه را با همان مسیر موجود می‌سازد و انتخاب می‌کند؛ نام نقش برای نقش‌های سیستمی فقط‌خواندنی است و تغییر دسته، مجوزهای پایهٔ نقش را دست‌نخورده می‌گذارد.

- نمایش هشدار ذخیره محلی و دلیل رد ذخیره اطلاعات پرسنل؛ تشخیص ذخیره در صف برای پرسنل جدید و موجود بدون وابستگی به شناسه.
- اصلاح نمایش انتخاب جنسیت و ارتفاع کارت‌های نقش پرسنلی در نمایشگرهای باریک.
- راهنمای لزوم استفاده از سمت شغلی موجود در سرور.
- تغییر دفتر فعال: هنگام شکست، دلیل واقعی (دسترسی، اعتبارسنجی، شبکه) به‌جای جملهٔ عمومی «تغییر دفتر فعال انجام نشد.» نمایش داده می‌شود.
- انتخاب دفتر پس از ورود: اگر انتخاب دفتر رد شود، دلیل فارسی نمایش داده می‌شود و دکمه‌ها دوباره قابل لمس می‌مانند (بدون صفحهٔ مرده یا حالت در‌حال‌انتظار بی‌پایان).

- شرط و مسیر: قواعد مستقل با شناسهٔ پایدار، ترکیب همه/حداقل یکی، منابع واقعی فرم شروع و اقدام قبلی، مقایسهٔ دقیق عدد و بازهٔ تاریخ شمسی اضافه شد. دو خروجی فقط از نمودار متصل می‌شوند؛ آزمون داخل فرم صرفاً اعتبارسنجی ساختاری است. تنظیمات قبلی بدون مهاجرت حفظ می‌شوند؛ نیازمند بک‌اند هماهنگ شرط نسخهٔ ۲ است.

- شرط و مسیر: فرم تنظیمات کامل شد؛ شمارهٔ پویای بخش‌ها، انتخاب پرسنل/واحد برای مقادیر ارجاعی، نمایش واحد پول کنار مبلغ، و بخش «آزمایش شرط» با مقادیر نمونه و اجرای آزمایشی روی سرور (با پیام فارسی برای سرور قدیمی، بدون دسترسی و خطا).
- شرط و مسیر: روی سرور قدیمی (بدون روش آزمایش شرط) پیام فارسی «پشتیبانی نمی‌شود» به‌جای متن انگلیسی سرور نمایش داده می‌شود؛ برچسب‌های خروجی فارسی می‌شوند (بدون True/False و Canvas)؛ نتیجهٔ اجرای آزمایشی پس از هر تغییر در شرط یا نمونه پاک می‌شود؛ مقدار ارجاعی «کاربر» با انتخاب‌گر کاربر ذخیره می‌شود و نمونهٔ مقادیر ارجاعی (پرسنل/واحد/کاربر) همان انتخاب‌گر مقدار را به‌کار می‌برد.

- ممیزی تأیید/رد: پیش‌نمایش بازشوندهٔ خروجی‌های واقعی با هندسه و رنگ‌های مشترک نمودار و ورود به فرم موجود مقصد اضافه شد. انتخاب‌های پیش‌نویس بدون ایجاد ایستگاه یا درخواست نمایش داده می‌شوند. ذخیرهٔ تغییر نامرتبط دیگر نقش‌ها یا واحدهای تأییدکنندهٔ قبلی را به اولین مورد تقلیل نمی‌دهد. ایجاد مقصد با انصراف امن، ذخیرهٔ اتمیک و اتصال فرم تکمیلی منتشرشده هنوز تکمیل نشده‌اند؛ گزارش ممیزی را ببینید.

- صفحهٔ جزئیات کامل واحد از چارت با شناسهٔ واقعی باز می‌شود؛ ویرایش نام و توضیحات، انتقال با حفظ زیرشاخه، حذف با بررسی وابستگی، افزودن زیرواحد و ایجاد/ویرایش جایگاه در بخش مرتبط همان صفحه انجام می‌شوند. انتساب و تاریخچه از داده‌های موجود منابع انسانی استفاده می‌کنند و بازگشت، انتخاب چارت را حفظ می‌کند؛ مسیر مدیریت جداگانه و فرم محدودِ عنوان جایگاه حذف شدند. API و قواعد امنیتی تغییر نکردند.
- عنوان، توضیح، دکمهٔ ذخیره و پیام انصراف فرم ویرایش دفتر کار با حالت ویرایش هماهنگ شد؛ پیشنهاد اطلاعات نمونه فقط در ایجاد دفتر نمایش داده می‌شود.

## 0.30.0+51

Paired backend: the merged `fix/review-followups` and setup reset changes (preview keys `blocking_users`/`blocking_roles` are optional, older servers work).

- Setup reset: the page shows the users and roles that block a reset, reaches `perform`, and never clears non-synced local records.
- Workflow delete uses the dedicated `delete_workflow` endpoint; manual starts send an idempotent `request_id`.
- Workflow designer and task detail fixes from the colleague-commit review (End-stage failure reload, no emit after close, offline flag kept on reassign).

- بازنشانی راه‌اندازی: بایگانی پیش‌نویس‌های ساختار سازمانی دیگر به‌اشتباه عملیات ارسال‌نشده محسوب نمی‌شود؛ کاربران و نقش‌های مانع حذف با عنوان فارسی در پیش‌نمایش نمایش داده می‌شوند.

- دکمهٔ بازنشانی موقت دفتر در صفحهٔ لاگین تنها با فعال‌سازی پرچم کامپایل ASOUD_SETUP_RESET یا حالت دیباگ نمایش داده می‌شود. ویرایش گردش‌کار قدیمی (بدون تنظیمات نسخه ۱ شروع) بدون نیاز به تنظیم دوبارهٔ شروع ذخیره می‌شود. افزودن مرحله در طراح با خطای افزودن گام پایان، مرحله را حفظ کرده، طرح را دوباره بارگذاری می‌کند و پیام مشخص نشان می‌دهد.

- اصلاح دو آزمون ساختار سازمانی برای مدیر سیستم و کاربر منابع انسانی: وجود مدیرعامل اکنون جداگانه در کارت چارت و ردیف جایگاه بررسی می‌شود. نمایش عمدی عنوان در بخش جزئیات دیگر به‌اشتباه کارت تکراری محسوب نمی‌شود؛ کنترل حالت خالی و مجوزهای مشاهده حفظ شد.

- کشوی انتخاب درخواست/سند: دکمه‌های تأیید و انصراف کنار هم قرار گرفتند و توضیح آبی به محتوای اسکرول‌شونده منتقل شد تا پایین کشو فضای کمتری اشغال کند؛ منطق انتخاب و ذخیره تغییری نکرد.

- ساختار سازمانی: قبل از ایجاد چارت، حتی با وجود واحدهای مرجع سرور، صفحهٔ انتخاب روش ایجاد خالی از ساختار است. همهٔ زیرواحدهای مستقیم در دو ستون هم‌اندازه و بدون صفحه‌بندی نمایش داده می‌شوند؛ مدیرعامل نیز بخش جایگاه‌ها و جزئیات دارد. برگشت، انتخاب یا ویرایش داخلی را یک مرحله عقب می‌برد و ورودی خلاصه حذف شد. حذف صریح چارت در منوی ابزارها با تأیید، ذخیرهٔ سرور و پاک‌کردن پیش‌نویس‌های همین حساب انجام می‌شود؛ دفتر، پرسنل، نقش‌ها و واحدهای مرجع حذف نمی‌شوند. نیازمند بک‌اند هماهنگ.

- ممیزی فرم تأیید/رد و هماهنگی بخش‌های امن با مرجع: کارت‌های اطلاعات، مسئول واحد، مهلت، تصمیم و مسیرها؛ پیش‌نمایش فقط‌خواندنی فرم متصل به شروع؛ تأیید پیش از حذف اتصال تصمیم غیرفعال. پیش‌فرض مرحلهٔ تأییدِ جدید «همه» است و سیاست ذخیره‌شدهٔ قبلی حفظ می‌شود. محدودیت‌های فرم تکمیلی منتشرشده، ایجاد مقصد با انصراف امن، ادامهٔ اصلاح، نتیجهٔ پایان و ذخیرهٔ اتمیک در docs/reviews/approval-form-audit.md ثبت شدند؛ موتور یا دادهٔ قبلی تغییر نکرده است.

- رفع تک شکست باقی‌ماندهٔ CI کارت‌های نقش در عرض ۳۲۰: ارتفاع مشترک عنوان‌ها از اندازه‌گیری واقعی هر دو متن، عرض داخلی کارت، فونت، حاشیهٔ تم و مقیاس متن محاسبه می‌شود؛ فرض ثابتِ دو خط حذف شد. انتظار هم‌ترازی تست تغییر نکرده است؛ تست محلی اجرا نشده است.

- اصلاح سه علت شکست CI رابط: کارت‌های روش ثبت اقدام و تنظیمات شروع اکنون سطح رنگی و کادر را روی خود Material رسم می‌کنند تا اثر لمس زیر پس‌زمینه پنهان نشود؛ عنوان کارت‌های نقش در عرض کم هم‌تراز شد. تست شروع دستی پیش از لمس، کنترل را کامل در دید قرار می‌دهد؛ هیچ انتظار عملکردی یا بررسی خطایی حذف نشده است. تست محلی طبق درخواست قبلی اجرا نشده است.

- اقدام کاربر: روش پیشنهادی «ثبت گزارش ساده» فقط گزارش انجام اقدام می‌گیرد؛ روش دوم فرم منتشرشدهٔ موجود را انتخاب می‌کند. تنظیمات تکمیلی در یک بازشو به دسترسی اصلی، پیوست، پیش‌نویس و واگذاری مجدد محدود شدند. واگذاری از فهرست افراد مجاز سرور، همان وظیفه را با حفظ سابقه و داده‌های ذخیره‌شده منتقل می‌کند. ساختار سازمانی نمونه در ورود بدون حساب خودکار نمایش داده نمی‌شود؛ نقش‌های سازمانی نصب تازه همچنان خالی‌اند و نقش‌های امنیتی حذف نشده‌اند. نیازمند بک‌اند هماهنگ؛ تست اجرا نشده است.

- فرم ایجاد گردش‌کار: فیلد مستقل ماژول حذف شد؛ انتخاب ماژول در کشوی درخواست/سند همان دسته‌بندی واقعی گردش‌کار و فیلتر فرم‌ها را تعیین می‌کند. کشو ۱۲ پیکسل منطقی پایین‌تر می‌آید. تنظیمات اضافی در همان فرم، به‌صورت بازشوی درون‌صفحه با چهار بخش و تأیید مستقل نمایش داده می‌شود.
- طراح اقدام کاربر: انتخاب فرم ساده، پیش‌نمایش نتیجه و شرح اقدام را داخل همان کارت باز می‌کند؛ انتخاب فرم موجود، فهرست جست‌وجوپذیر درون‌فرم با داده‌های واقعی و نسخهٔ منتشرشده دارد. پیش‌نمایش هیچ دادهٔ اجرایی ثبت نمی‌کند و مسئول انجام از همان APIها و مجوزهای موجود استفاده می‌کند.

- صفحهٔ ورودی مدیریت نقش‌ها با مرجع ظاهری هماهنگ شد: توضیح کارت آمار، زیرعنوان و نشان پیشنهادی قالب، دو کارت کنارهمِ ایجاد نقش جدید و ورود از اکسل، و دکمهٔ پایین مشکی و گرد. آمار واقعی، مسیرهای فعلی و مجوزها حفظ شدند؛ ایجاد دسته همچنان در فهرست نقش‌ها در دسترس است.

- کشوی انتخاب درخواست/سندِ شروع تا زیر توضیح هدر باز می‌شود و ماژول انتخابی علاوه بر فیلتر، دسته‌بندی گردش‌کار را ذخیره می‌کند. روش ایجاد داخل همان کارت باز می‌شود؛ بازطراحی از الگو یا گردش موجود، کپی مستقل و بدون تغییر اصل و سوابق است.
- «اقدام کاربر» روش ثبت نتیجهٔ ساده یا فرم منتشرشدهٔ موجود دارد؛ طراح فقط تنظیم می‌کند و مجری از همان نمایشگر فرم (محاسبات، جدول و فایل مجاز) استفاده می‌کند. صف مشترک ابتدا دریافت می‌شود؛ پیگیری و مانع مرحله را جلو نمی‌برند؛ پیش‌نویس جداست و خطا اطلاعات واردشده را حفظ می‌کند. ارجاع واحد/نقش/شخص مبنا از داده و مجوز واقعی استفاده می‌کند. نیازمند بک‌اند هماهنگ؛ هیچ تست یا اجرای واقعی انجام نشد. تصاویر پایهٔ قدیمی فرایندساز بازتولید نشدند.

- شروع مجددِ رکورد خاتمه‌یافته فقط با پرچم مجاز سرور در صفحهٔ پیگیری ارائه می‌شود؛ علت تازه و شناسهٔ اصلی به همان API اجرا ارسال می‌شوند و سابقهٔ قبلی حفظ می‌شود. بستن پنجرهٔ شروع هنگام ثبت مسدود است.

- تنظیمات شروع گردش‌کار به فرم موجود اضافه شد؛ مشخصات، ظاهر و روش ایجاد حفظ شده‌اند. انتخاب درخواست/سند از وظیفهٔ کاربر به شروع منتقل شد؛ حالت دستی نقش‌های مجاز و علت واقعی آغازکننده دارد. کشوی تنظیمات اضافی فقط چهار بخش مورد تأیید را نمایش می‌دهد. ذخیرهٔ ناموفق تنظیمات، پیش‌نویس تکراری نمی‌سازد. نیازمند بک‌اند هماهنگ؛ مجوز و نتیجهٔ واقعی شروع از سرور دریافت می‌شود.

- نودهای فرایندساز از همان هفت نوع موجود به دایره، مستطیل گرد، شش‌ضلعی، لوزی، متوازی‌الاضلاع، کپسول و هشت‌ضلعی با زمینه‌های ملایم نگاشت شدند. عنوان‌ها چندخطی‌اند و خطوط به مرز واقعی شکل متصل می‌شوند. خروجی‌های تأیید/رد/اصلاح مطابق ترکیب مسیرهای ثبت‌شده خودکار جانمایی می‌شوند؛ شناسه‌ها، مقصدها، مختصات ذخیره‌شده، API و موتور اجرا تغییر نکرده‌اند.

- اصلاح آزمون پیش‌نمایش حضور و غیاب در ابتدای ماه: بررسی سابقهٔ مرخصی با ماه کامل قبلی انجام می‌شود و روز اول ماه جداگانه بدون مرخصی ساختگی بررسی می‌شود. پوشش RTL به عرض ۴۳۰ نیز گسترش یافت؛ منطق و دادهٔ واقعی برنامه تغییر نکرد.

- بازنشانی دفتر: حذف سرور از دکمهٔ ورود با تأیید مدیر پیگیری می‌شود؛ فقط پس از رسید قطعی سرور، پیش‌نویس‌های ساختار و نقش‌ها و اطلاعات محلی همان حساب/سرور/دفتر پاک می‌شوند. خطای پاک‌سازی دستگاه حذف سرور را تکرار نمی‌کند. نام کاربری و رمز و اطلاعات سایر حساب‌ها حفظ می‌شوند. نیازمند بک‌اند هماهنگ و فعال‌سازی موقت سرور؛ هیچ حذف واقعی در توسعه انجام نشده است.

- پنجرهٔ جزئیات گردش‌کار با کارت سفید، نشان وضعیت، اطلاعات نسخه/درخواست مرتبط و گزارش واقعی مراحل و مسیرها بازطراحی شد. اطلاعات هنگام باز شدن از طرح ذخیره‌شده دریافت می‌شود؛ موارد تکمیل‌شده با خلاصهٔ قدیمی ناقص نشان داده نمی‌شوند. عملیات حذف و تغییر وضعیت فقط در منوی کارت باقی مانده‌اند.

- منوی کارت گردش‌کار: فعال/غیرفعال‌سازی به API موجود متصل شد؛ پس از تأیید سرور کارت و فیلتر جاری تازه می‌شوند. حذف با تأیید، فقط برای طراحی‌های غیرسیستمی دارای مجوز سرور نمایش داده می‌شود؛ خطا دلیل فارسی دارد و وضعیت قبلی حفظ می‌شود. چیدمان و ظاهر کارت‌ها تغییر نکرد. نیازمند استقرار هم‌زمان اصلاح محافظت حذف/فعال‌سازی بک‌اند.

- پایدارسازی دو تست باقی‌ماندهٔ فاصلهٔ پایین گردش‌کار: پس از ساخته‌شدن ردیف‌های انتهایی، رسیدن به maxScrollExtent تازه بررسی می‌شود؛ شرط دقیق انتهای اسکرول و تمام بررسی‌های هم‌پوشانی حفظ شدند. بدون اجرای تست محلی.

- اصلاح رگرسیون‌های تست گردش‌کار: پیمایش تا ساخته‌شدن ردیف‌های انتخابگر، انتظار برای اتمام چیدمان پیش از لمس کنترل‌های فرم، و بررسی هندسی فاصلهٔ فهرست از دکمه و نوار پایین به‌جای padding قدیمی. بررسی‌های عدم انتخاب پیش‌نویس، حفظ تنظیمات و نبود ثبت ناخواسته حفظ و تقویت شدند؛ تست‌ها طبق درخواست اجرا نشدند.

- اتصال «انتخاب درخواست یا سند» به ارسال واقعی فرم اصلی: کشوی جست‌وجو و ماژول‌ها، حفظ عنوان و توضیحات مرحله، نمایش اطلاعات اصلی به‌صورت فقط‌خواندنی و ویرایش مجدد تنظیمات همان مرحله؛ فرم یا سند تکراری ساخته نمی‌شود. نیازمند بک‌اند هماهنگ و migration.
- دکمهٔ موقت بازنشانی در ورود: احراز هویت مدیر، پیش‌نمایش محدودهٔ حذف، تأیید بکاپ و رمز مجدد، پیگیری عملیات سرور و خروج پس از تأیید موفقیت؛ نام کاربری و رمز حفظ می‌شوند. فقط با فعال‌سازی صریح سرور کار می‌کند. تست و حذف واقعی اجرا نشده است.

- بازطراحی ایجاد گردش‌کار با کارت مشخصات، انتخاب رنگ و آیکن، پیش‌نمایش و کشوی روش ایجاد؛ الگوی آماده به پیش‌نویس مستقل کپی می‌شود. دکمهٔ ایجاد بالای منوی پایین قرار گرفت و ظاهر شروع/پایان بهبود یافت. تنظیمات وظیفهٔ تازه بلافاصله باز می‌شود و لمس شکل، همان مرحله را ویرایش می‌کند. نیازمند بک‌اند جدید workflow_templates؛ بدون اجرای تست. تکمیل اتصال ارسال واقعی و بازنشانی سرور در مدخل‌های جدید همین بخش آمده است.

- امضاهای پیش‌نمایش قرارداد در عرض کم به سطر بعد می‌روند تا صفحه در عرض ۳۲۰ پیکسل سرریز نداشته باشد.

- نهایی‌سازی گواهی اشتغال از زمان بازشدن تأییدیه در برابر لمس تکراری محافظت می‌شود؛ انصراف، دکمه را دوباره فعال می‌کند.

- دکمه چاپ پیش‌نمایش قالب و قرارداد ذخیره‌نشده، نیاز به ذخیره سند و دریافت خروجی سرور را توضیح می‌دهد و موفقیت چاپ را بدون تولید فایل اعلام نمی‌کند.

- دریافت فهرست احکام استخدام و تغییر حقوق مستقل از قالب پایان می‌یابد؛ خطای قالب دلیل و تلاش دوبارهٔ مستقل دارد.

- خطای فهرست قراردادها با دلیل فارسی و تلاش دوباره نمایش داده می‌شود؛ خطا دیگر به‌صورت فهرست خالی نشان داده نمی‌شود.

- پس از پاسخ نامطمئن ایجاد مسئول منابع انسانی، دریافت وضعیت با ایجاد حساب در سرور همراه همگام است؛ تا پاسخ قطعی، ویرایش مشخصات و رمز قفل می‌ماند.
- بخش شماره، تاریخ و امضای گواهی اشتغال در عرض کم شکسته می‌شود تا چاپ بدون سرریز قابل استفاده باشد.

- تاریخ حکم استخدام از امروز آغاز و تاریخ اسناد به شمسی نمایش داده می‌شود؛ جمع حقوق ناموجود با «اطلاعات موجود نیست» نمایش داده می‌شود و شناسه جایگزین کد پرسنلی نمی‌شود.

- خدمات اسناد منابع انسانی در خانه برای نقش‌های مجاز یکسان نمایش داده می‌شود؛ قالب قرارداد ورودی جدا دارد و برای کارشناس منابع انسانی پنهان است.

- چاپ احکام استخدام و تغییر حقوق از HTML سرور انجام می‌شود؛ تبدیل PDF اسناد پرسنلی مشترک است و چاپ تکراری و خطا مدیریت می‌شود.

- شروع قرارداد تازه از تاریخ شمسی امروز تعیین می‌شود؛ پایان قرارداد مدت‌معین باید وارد شود و اعتبار و ترتیب تاریخ‌ها پیش از ذخیره کنترل می‌شود.

- انتخاب پرسنل در حکم تغییر حقوق، خطا و دکمه دریافت دوباره مستقل از فهرست احکام دارد.

- چاپ گواهی اشتغال خروجی رسمی سرور را به PDF تبدیل و پنجره چاپ را باز می‌کند؛ ثبت تکراری چاپ و خطا مدیریت می‌شود.

- با تغییر پرسنل یا تاریخ اجرای حکم، حقوق قبلی پاک می‌شود و پاسخ درخواست‌های قدیمی انتخاب تازه را تغییر نمی‌دهد.

- خطای دریافت قالب یا پرسنل در صدور قرارداد با پیام فارسی و تلاش دوباره نمایش داده می‌شود.

- دلیل فارسی سرور برای خطای اعتبارسنجی دریافت و ثبت سال مالی نمایش داده می‌شود.

- پس از پاسخ نامطمئن ایجاد مسئول منابع انسانی، ویرایش و تکرار ثبت تا دریافت دوباره وضعیت سرور بسته می‌ماند.

- بازگشت فرم معرفی اولین مسئول منابع انسانی پس از سال مالی؛ نمایش دلیل فارسی رد سرور، پایان وضعیت ثبت در خطا و امکان تلاش مجدد. مسیر «بعداً» مطابق قرارداد اختیاری سرور حفظ شده است.

- نمایش مشخصات مدیر سیستم پیش از ایجاد دفتر در نخستین ورود، با حفظ تقدم تغییر رمز اجباری.

- کلید یکتای هر فرم قرارداد در تلاش مجدد ذخیره و صدور حفظ می‌شود تا قرارداد تکراری ایجاد نشود.

- هماهنگی شناسه‌های پایدار، تاریخ‌های ارسالی و پاسخ‌های قالب و صدور قرارداد با قرارداد سرور؛ حذف اطلاعات پرسنلی ساختگی هنگام خطا.

- چاپ قراردادهای ذخیره‌شده از خروجی رسمی سرور شامل سربرگ و هشدار پیش‌نویس استفاده می‌کند.

- دسترسی ویرایش قالب قرارداد بر اساس مجوز کاربر تعیین می‌شود و به‌صورت پیش‌فرض بسته است.

- افزودن قالب‌ساز و صفحه صدور قراردادهای پرسنلی: طراحی قالب قرارداد کار با مواد تاشو، ویرایش درون‌صفحه‌ای زیر ماده، درج فیلدهای کاتالوگ پرسنل/شرکت در محل نشانگر، جدول تکرارشونده حقوق و مزایا با اتصال به فیلدهای حقوقی؛ صفحه مدیریت قراردادهای پرسنلی با جست‌وجو، فیلتر وضعیت و صفحه‌بندی سمت سرور، فرم صدور با تفکیک فیلدهای سیستمی، نمایش صریح «اطلاعات موجود نیست» برای اقلام حقوقی ناقص و پیش‌نمایش چاپ A4 با نشان پیش‌نویس.
- صدور و قالب‌ساز گواهی اشتغال به کار: مدیریت قالب نسخه‌دار با بندهای پویا و جدول حقوق اختیاری در کتابخانه اسناد، و ناحیه صدور مستقل گواهی‌های پرسنلی با جست‌وجوی سرور، فیلتر وضعیت، ثبت پیش‌نویس، بازبینی، نهایی‌سازی و پیش‌نمایش چاپ رسمی A4 در مسیر منابع انسانی.
- قالب حکم استخدام: انتخاب منبع از کاتالوگ واقعی حقوق، افزودن و حذف قلم با شناسهٔ پایدار و انتخاب دورهٔ پرداخت؛ خطای دسترسی کاتالوگ مستقل نمایش داده می‌شود.

- احکام استخدام: مدیریت احکام پرسنلی، صدور حکم جدید با پرسنل، واحد، جایگاه، محل خدمت، تاریخ اجرای مستقل، اقلام متصل حقوقی با نمایش صریح اطلاعات ناموجود، بازبینی و پیش‌نمایش چاپ A4 با نوار پیش‌نویس، ارسال گردش‌کار و ویرایش و انتشار قالب مصوب افزوده شد.

- مخزن دادهٔ حکم استخدام، فهرست پرسنل و snapshot حقوق را از API می‌خواند و وضعیت صریح «اطلاعات موجود نیست» را نگه می‌دارد.
- سطرهای اطلاعات پرسنل در فرم معرفی‌نامه در عرض کم شکسته می‌شوند تا متن ناموجود یا نام طولانی سرریز نکند.

- کد پرسنلی ناموجود با «اطلاعات موجود نیست» نمایش داده می‌شود و جست‌وجوی انتخاب پرسنل ارقام فارسی را می‌پذیرد؛ شناسهٔ رکورد جایگزین کد نمی‌شود. آزمون‌های جدید طبق درخواست مالک اجرا نشده‌اند.

- گردش کار صدور معرفی‌نامه از گردش‌های آمادهٔ شرکت انتخاب می‌شود؛ سند ارسال‌شده تا تأیید نهایی در وضعیت «در جریان» می‌ماند و اقدام صدور مجدد نشان داده نمی‌شود. تغییرات و آزمون‌های جدید طبق درخواست مالک اجرا نشده‌اند.

- دسترسی ویرایش قالب معرفی‌نامه از پاسخ سرور گرفته می‌شود و چاپ سند از خروجی چاپ سرور استفاده می‌کند.

- کلید یکتای ذخیره و صدور معرفی‌نامه در تلاش مجدد حفظ می‌شود و دکمه‌های فرم تا پایان صدور غیرفعال می‌مانند.

- معرفی‌نامه پرسنل به بانک‌ها و سازمان‌ها: ایجاد صفحات مدیریت و صدور معرفی‌نامه (`PersonnelIntroductionLettersPage`، `PersonnelIntroductionLetterFormPage`، `PersonnelIntroductionLetterPreviewPage`) و طراح قالب نسخه‌دار (`PersonnelIntroductionLetterTemplateBuilderPage`)، با بندهای تاشو، کشوی درج فیلدهای پویا، جست‌وجوی سرور، پیش‌نویس، صدور رسمی و چاپ A4 بدون سرریز در عرض‌های ۳۲۰، ۳۹۰ و ۴۳۰ پیکسل در جهت راست‌به‌چپ (RTL).
- پیاده‌سازی کامل احکام تغییر حقوق و مزایا: صفحهٔ صدور و مدیریت، ویرایش و انتشار قالب ۶ ماده‌ای مصوب، جدول مقایسه مقادیر قدیم و جدید به تفکیک دوره، پیش‌نویس بدون تغییر حقوق زنده، ارسال به گردش‌کار و اعمال رسمی پس از تأیید نهایی بر سیستم حقوق و دستمزد با شناسه یکتای عملیات؛ اتصال به منوی خدمات منابع انسانی و کنترل دسترسی بر اساس نقش‌ها.

- عبور مستقیم از بررسی نهایی راه‌اندازی به خانه پس از ثبت سال مالی، حتی اگر سرور قدیمی تأیید نهایی را رد کند. این مسیر حساب یا مجوز ایجاد نمی‌کند و تکمیل راه‌اندازی را به‌دروغ ثبت نمی‌کند؛ تأیید سروری همچنان دکمهٔ جدا دارد. بدون اجرای تست به درخواست کاربر.

- حذف مرحلهٔ اجباری ثبت اولین مسئول منابع انسانی از راه‌اندازی دفتر: پس از سال مالی، بررسی نهایی و ورود به خانه انجام می‌شود. حساب‌های قبلی حفظ می‌شوند. نیازمند بک‌اند هماهنگ با تکمیل اختیاری منابع انسانی؛ بدون اجرای تست به درخواست کاربر.

- هماهنگی فرم‌های درون‌صفحه‌ای با تصاویر جدید: ویرایش مداد زیر فهرست جایگاه‌ها، ایجاد زیرواحد پس از همان فهرست و ایجاد جایگاه بلافاصله زیر چارت؛ قاب آبی، فیلدهای گرد، واحد/والد قفل‌شده و ذخیرهٔ سیاه. توضیحات زیرواحد با API واقعی روی Department ذخیره می‌شود؛ نیازمند بک‌اند جدید و `bench migrate`.

- مدیریت ساختار سازمانی بدون سه تب قدیمی، با انتخاب پیش‌فرض ریشهٔ واقعی، مسیر سرمه‌ایِ قابل بازگشت، باز/بسته‌شدن شاخه، چهار فرزند مستقیم در صفحه و خطوط اتصال؛ دکمه‌های باریک افزودن پس از فرزندان قرار دارند. فرم‌های ایجاد، ویرایش و انتساب در همان صفحه استفاده می‌شوند و قابلیت‌های قبلی از منوی ابزارها قابل دسترسی‌اند. شناسه‌ها و داده‌های اصلی تغییر نکرده‌اند. API فعلی انتساب فقط تاریخ واقعی ثبت/پایان را سمت سرور نگه می‌دارد و بازهٔ دلخواه یا توضیحات واحد را پشتیبانی نمی‌کند؛ فیلد صوری اضافه نشده است.

- اصلاح اسکرول آزمون ساختار خالی در عرض‌های باریک: پیش از انتخاب مرحلهٔ جایگاه‌ها، فهرست به ابتدای واقعی برمی‌گردد تا دکمه زیر سربرگ ثابت قرار نگیرد؛ قابل‌کلیک بودن دکمه نیز بررسی می‌شود.

- هماهنگ‌سازی آزمون‌های قدیمی CI با اعتبارسنجی رقم کنترل کد ملی و فرم مرحله‌ای ساختار دستی: دادهٔ موفق کد ملی اصلاح و رد کد نامعتبر قبل از فراخوانی مخزن بررسی می‌شود؛ آزمون ساختار خالی در عرض‌های ۳۲۰، ۳۹۰ و ۴۳۰ به کنترل‌های فعلی متصل شد. اعتبارسنجی محصول ضعیف نشده است.

- اصلاح توقف CI در مرحلهٔ تحلیل: حذف پارامترهای بلااستفادهٔ `preview` و `knownRows` و شاخه‌های غیرقابل‌دسترسی آن‌ها از درخت سازمانی؛ رفتار مسیرهای فعال و تنظیمات سخت‌گیرانهٔ تحلیل حفظ شده‌اند.

- فارسی‌سازی عنوان‌های استاندارد انگلیسی در کارت‌ها، چارت، جست‌وجو، انتخاب واحد و جایگاه، پیش‌نمایش و جزئیات ساختار؛ نام‌های اختصاصی و شناسه‌های اصلی حفظ می‌شوند. فرم ویرایش، عنوان ترجمه‌شدهٔ دست‌نخورده را به نام اصلی برمی‌گرداند تا تغییر ظرفیت یا بالادستی باعث تغییر نام ناخواسته نشود. قالب‌های آمادهٔ داخلی همچنان با عنوان‌های فارسی ثبت می‌شوند؛ بدون تعویض بک‌اند یا مهاجرت داده.

- تکمیل مراحل دوم و سوم راه‌اندازی اولین دفتر: حساب مسئول منابع انسانی با نام کاربری، موبایل یا ایمیل و رمز موقت حداقل ۸ نویسه، بدون ساخت پرونده؛ خلاصهٔ واقعی سال مالی و مسئول، تأیید نهایی سروری و ورود به خانه. هیچ کد دعوت نمایشی به‌عنوان واقعی نمایش داده نمی‌شود. نیازمند بک‌اند جدید و اجرای migration؛ بررسی دستگاه و تست اجرا نشده‌اند.

- پس از ساخت اولین دفتر، صفحهٔ راه‌اندازی با کارت سال مالی، تاریخ شمسی شروع و پایان محاسبه‌شده باز می‌شود. ثبت از مسیر موجود Fiscal Year انجام و با بازخوانی سرور تأیید می‌شود؛ ورود دوبارهٔ مدیر، مراحل ثبت‌نشده را ادامه می‌دهد؛ درصد پیشرفت ساختگی نمایش داده نمی‌شود. نیازمند بک‌اند دارای مسیر `setup-first-office`.

- فرم دفتر حقیقی/حقوقی: اعتبارسنجی تعداد و رقم کنترلی کد/شناسه ملی، موبایل ۱۱ رقمی با ۰۹ و کد پستی ۱۰ رقمی با پشتیبانی از ارقام فارسی؛ اصلاح پذیرش دامنه و URL وب‌سایت، کیبورد ایمیلی برای سایت و راهنمای زبان فارسی برای متن‌ها؛ اصلاح خروج از فرم و حذف بخش مالی و کدینگ بدون حذف داده‌های ذخیره‌شده.

- پالایش راه‌اندازی اولیه ساختار سازمانی: کارت‌های هم‌اندازهٔ دستی و اکسل، انتقال دانلود و انتخاب فایل به صفحهٔ اکسل، و مراحل واحدها/جایگاه‌ها/بررسی برای ورود دستی. پیش‌نویس‌ها فقط پس از تأیید از مسیر تراکنشی موجود ثبت می‌شوند؛ صفحه مدیریت و دکمهٔ بازگشت به انتخاب روش حفظ شده‌اند. هیچ داده یا اسکیمایی تغییر نکرده است. طبق درخواست، تست جدید نوشته یا اجرا نشده است.

- اصلاح: صفحهٔ جزئیات دستور خواندن‌های `reports`، `history` و `download_attachment` را مثل نوشتن در صف همگام‌سازی می‌فرستاد و سرور آن را رد می‌کرد («عملیات در سرور تکمیل نشد»)؛ این سه نام اکنون خواندنی‌اند.

- افزودن دکمهٔ انتخاب روش ایجاد ساختار (قالب فارسی، اکسل یا دستی) به صفحهٔ ساختار موجود برای کاربران مجاز؛ بازگشت، اطلاعات ساختار را تازه می‌کند. ساختار قبلی حذف یا جایگزین نمی‌شود؛ قالب‌های داخلی از قبل فارسی هستند و به تغییر بک‌اند یا تغییر نام رکوردهای موجود نیاز ندارند.

- نمای متمرکز ساختار سازمانی: مسیر واقعی واحدها با شناسه ثابت، شبکه دو ستونه و صفحه‌بندی چهار زیرواحد، فرم‌های افزودن/ویرایش/جابه‌جایی و بررسی حذف داخل صفحه، حفظ زمینه واحد و هشدار تغییرات ذخیره‌نشده. جایگاه‌ها با ظرفیت، تصویر متصدیان، منوی اختصاصی و جریان انتصاب موجود نمایش داده می‌شوند. کارت ساختگی مدیرعامل حذف شد؛ جایگاه‌های ریشه واقعی جدا از سلسله‌مراتب واحدها مشخص‌اند. پیش از انتشار، بک‌اند دارای `preview_delete_position` باید مستقر باشد.

- اصلاح پس‌زمینهٔ کارت زیرواحدها با سطح Material تا افکت لمس پنهان نشود و خطای Flutter در اندازه‌های مختلف رخ ندهد. تست حذف با مسیر جدید صفحهٔ مستقل هماهنگ شد و همچنان ترتیب بررسی وابستگی، تأیید و یک‌بار حذف را بررسی می‌کند.

- ورود و راه‌اندازی اولیه: صفحه ورود فشرده («ورود به آسود») با بررسی نشانی سرور (اجبار https در نسخه عملیاتی، فهرست سرورهای مجاز با `ALLOWED_SERVER_HOSTS`)، نام کاربری بازیابی‌شده برای هر سرور، چک‌باکس «ذخیره رمز عبور در این دستگاه» (پیش‌فرض خاموش؛ فقط Keychain/Keystore، در وب مدیر رمز مرورگر، هرگز SharedPreferences) و پیوند «رمز عبور خود را فراموش کرده‌اید؟». خروج، نشست سرور را باطل می‌کند و سرور و نام کاربری و (در صورت رضایت کاربر) رمز ذخیره‌شده را نگه می‌دارد؛ رمز ذخیره‌شده‌ای که سرور نپذیرد پاک می‌شود. هیچ ورود بیومتریک وجود ندارد.
- مسیر پس از ورود از وضعیت سرور: تغییر اجباری رمز موقت ← ایجاد اولین دفتر (فقط مدیر کل، با همان فرم دفتر) ← مشخصات اولیه مدیر کل ← خانه؛ چنددفتره با بازیابی دفتر قبلی یا انتخاب؛ بدون دفتر پیام «هنوز دسترسی به دفتر کاری برای شما تعیین نشده است.». کاربران عادی هرگز این صفحه‌ها را نمی‌بینند. صفحه «مشخصات اولیه مدیر کل سیستم» (بدون نوار مرحله و بدون نوار پایین) و صفحه مشترک تغییر رمز (از فرم مشخصات و از بیشتر ← حساب کاربری ← امنیت حساب). نیازمند بک‌اند با ماژول‌های `session`، `onboarding` و `account_security` (قرارداد واقعی در docs/login-onboarding-audit.md بخش ۴). ورود با رمز موقت پیش از `login_state` به `current_user` تکیه نمی‌کند، چون سرور تا تغییر رمز همه نقاط پایانی دیگر را رد می‌کند. رمز فعلی اشتباه پاسخ ۴۱۷ است و نشست را پاک نمی‌کند. «رمز عبور خود را فراموش کرده‌اید؟» فقط وقتی `recovery_status.available` درست باشد نمایش داده می‌شود؛ بازیابی با کد یک‌بارمصرف و «فعال‌سازی حساب» با کد دعوت‌نامه اضافه شد. اولین دفتر با `onboarding.create_first_office` ساخته می‌شود و خروج با `session.logout`.
- خانه: کارت «راه‌اندازی دفتر کار» با «ادامه راه‌اندازی» و تعداد مراحل واقعی؛ منوی عملیات حسابداری را بر پایه وضعیت و مجوز باز می‌کند؛ مجوز مستقل «ایجاد دفتر کار» دکمه‌های ایجاد دفتر را کنترل می‌کند.
- نقش‌ها: نقش سراسری با «سطح دسترسی: سراسری» و «مشاهده مجوزها»؛ حالت «پیشرفته» دسترسی‌ها اکنون فهرست کامل عملیات هر منبع را نشان می‌دهد و با «متوسط» (چهار عملیات پایه) فرق دارد.
- گزارش کار: «ارسال به مافوق» همان `hr.save_report` را با وضعیت `Submitted` صدا می‌زند (متد `hr.submit_report` در سرور وجود ندارد) و بر پایه `review` پاسخ می‌گوید برای چه کسی یا برای مدیران ارسال شد. مدیر کل بدون پرونده پرسنلی هم گزارش می‌فرستد و دستور صادر می‌کند. فهرست `list_reports` فعالیت‌ها را برنمی‌گرداند، پس ارسال از ردیف فقط وقتی فعالیت‌ها روی دستگاه معلوم است ممکن است؛ مسیر اصلی دکمه «ارسال به مافوق» در برگه «گزارش امروز» است.
- نقش‌ها (قرارداد واقعی): `catalog.system_roles` و «مدیر کل سیستم» با «سراسری» و فهرست کامل مجوزها از `system_admin_permissions`؛ انتخاب دامنه نقش (سراسری یا مخصوص دفتر) در `save_role`؛ تخصیص و لغو نقش به‌ازای هر دفتر با `role_access.assign_role/unassign_role`؛ ماتریس دسترسی با `advanced_actions` و `advanced_grants` سرور (ساده فقط مشاهده، متوسط چهار عملیات، پیشرفته شامل ثبت قطعی، لغو، اصلاح، چاپ، ایمیل، خروجی، گزارش، اشتراک و ورود اطلاعات)؛ مجوز «ایجاد دفتر کار» از `capabilities.create_office` و نقش `ASOUD Office Creator`.
- منابع انسانی: «صدور رمز موقت» در مدیریت دسترسی پرسنل (`hr_onboarding.issue_temporary_password`، یک‌بار نمایش). مدل‌ها و فراخوانی `register_personnel` آماده است؛ فرم ثبت پرسنل هنوز به آن وصل نشده است.

- جزئیات واحد از کشوی پایین به صفحه مستقل تبدیل شد: مسیر راهنما، ویرایش عنوان داخل کارت، بخش بازشونده مدیریت با جابه‌جایی و حذف، کارت‌های زیرواحد و جایگاه و دکمه بازگشت به چارت. افزودن زیرواحد نیز در صفحه مستقل باز می‌شود؛ نام و شناسه داخلی واحد بالادستی روی صفحه افشا نمی‌شود.

- ساختار سازمانی: انتخاب کارت واحد، نمای مدیریت با ریشه مدیرعامل، واحد انتخاب‌شده و تمام زیرواحدهای مستقیم را باز می‌کند. جابه‌جایی دارای انتخاب مقصد معتبر و پیش‌نمایش است؛ حذف با بررسی وابستگی و تأیید انجام می‌شود. در نبود جایگاه ریشه، کارت نمایشی مدیرعامل باقی می‌ماند و رکورد پرسنلی ساختگی ایجاد نمی‌شود.

- نمایش ده قالب موجود منابع انسانی در فهرست مدیریت فرم‌ها؛ لمس کارت، فرم قابل تکمیل و ثبت را باز می‌کند. حذف از فهرست فقط برای مدیر سیستم و ویرایش با نسخه جدید انجام می‌شود. نیازمند بک‌اند دارای `open_builtin` و `remove_builtin`؛ ابتدا بک‌اند مستقر شود.
- تأیید تنظیمات پایه فیلد محاسباتی و جدول به تب پیشرفته می‌رود؛ انتخاب مجدد قالب، عنوان کپی را به‌روز می‌کند و لینک ورود به فرم‌های قدیمی حذف شده است.

## 0.29.0+50

Pairs with backend 0.17.0 (leave, mission, overtime, certificate, receipt confirmation and void/reissue need it).

- ابطال و صدور مجدد سند اجراشده: در منوی ⋮ جزئیات درخواست، مدیر منابع انسانی «ابطال سند» (با دلیل اجباری) و «صدور مجدد» (با تأیید) را می‌بیند؛ برای بقیهٔ کاربران پنهان است. نوار اجرا «سند ابطال شد» را با دلیل، ابطال‌کننده و زمان نشان می‌دهد و سوابق «ابطال سند» و «صدور مجدد سند» دارد. نیازمند بک‌اند با `void_native_document` و `reissue_native_document`.

- Presets: new raw forms «درخواست مرخصی» (real Leave Type source, daily or half-day, sensitive description and attachments), «درخواست مأموریت» (destination, purpose, optional shift, no holiday option) and «درخواست اضافه‌کار» (date, start and end time with «روز بعد»). They replace the two generic leave and mission cards and carry no execution mapping; the administrator maps «اجرای پس از تأیید» in the editor. The runtime and editor gain the `Leave Type` link source and the additive keys `before_or_equal` (half day inside the range) and `time_after` (end after start, next-day aware); the switch field keeps its ink visible inside coloured sections. Needs the backend executors `leave_application`, `mission`, `overtime` and the `Leave Type` source.

- Presets: the advance form (reason, description, notes, attachments), the settlement form (reason, description, notes) and the shift-change form (description, notes) mark those fields «اطلاعات حساس»; the server shows them only to the requester, workflow participants and HR/System managers, and never copies them into notification text, created documents or execution comments. The editor shows and keeps the flag. Needs the backend confidential-field change.

- جزئیات درخواست: وقتی گواهی اشتغال صادر شده باشد کارت «گواهی صادرشده» با شماره و تاریخ صدور و دکمه «دانلود گواهی» نمایش داده می‌شود (فقط برای درخواست‌دهنده و مدیران منابع انسانی؛ سرور سایرین را رد می‌کند و پیام فارسی نمایش داده می‌شود). اجرای `certificate_issue` را مدیر در ویرایشگر فرم («اجرای پس از تأیید») تنظیم می‌کند؛ قالب‌های آماده خام می‌مانند.

- کارتابل: وظیفهٔ «تأیید دریافت تجهیز» پس از ثبت پیش‌نویس تحویل تجهیز با نام تجهیز در «کارتابل من» دیده می‌شود؛ صفحهٔ وظیفه مشخصات تحویل را نشان می‌دهد و دو دکمهٔ «تأیید دریافت» و «عدم دریافت با ذکر علت» (علت اجباری) دارد. پیام‌های رد سرور (مثلاً حرکت لغوشده یا تأیید تکراری) همان‌گونه فارسی نمایش داده می‌شوند. نیازمند نقاط پایانی `request_followup` در سرور؛ بدون تغییر در دیگر وظیفه‌ها.

- Request detail: a request returned for correction shows a «برای اصلاح بازگردانده شد» banner with the reviewer's reason; the owner can tap «اصلاح درخواست» (only when the server allows it) to edit and resubmit, and the history shows «اصلاح و ارسال مجدد» with the old and new values.

- Request detail: a «عملیات اجرایی» card, a summary line, the requester message and the printout show whether the approved request was executed («تأیید شده، اجرا انجام نشده» until the server reports success); the history tab shows «مقدار قبلی ← مقدار جدید» for edits. Needs the backend `execution` block.
- فیلدهای فرم اکنون می‌توانند به‌عنوان «اطلاعات حساس» علامت‌گذاری شوند؛ دلیل رد یا بازگشت همیشه الزامی است و اقدام تأیید درخواست برای مالک نمایش داده نمی‌شود.
- Form editor: «اجرای پس از تأیید» loads execution kinds from the server and maps each field to a parameter. Workflow step forms use the same parameter picker; schema version and presets are unchanged. Requires the matching backend execution registry endpoint.
- Cartable task: «مشاهده درخواست» opens the full request read-only (no edit, cancel or decision controls).
- Request detail: a «وضعیت درخواست من» card for the requester and an «اقدام» card (approve, return, reject by the stage settings) for the user holding the open task.

- نمایش برنامه شیفت همکار اکنون نام فرم و فیلد انتخاب همکار را به سرور می‌فرستد تا دسترسی بررسی شود.

- فرم «درخواست تغییر شیفت» اکنون برنامه واقعی روزانه خود و همکار را نمایش می‌دهد و
  شیفت‌های پیشنهادی را به‌صورت جدول تاریخ و نوع شیفت دریافت می‌کند.

- Form builder: time comparison boxes, a «روز بعد» toggle for overnight traffic requests,
  current-contract start defaults with an explicit joining-date fallback, and native HRMS
  course, trainer, venue and attendee information in the training request template.
- Workflow step forms can compare approved amounts and per-row quantities with the original request, require a reduction reason, and keep request-derived table rows read-only.

- Form builder: record sources. New Link sources (attendance record, shift type, training event, assigned asset), «خود کاربر قابل انتخاب نباشد» on Employee links, read-only fields filled from the chosen record (`fetch_from`, picked in the editor as «مقدار از فیلد»), dependent links that reset when their filter field changes, `not_equal` («نباید برابر با فیلد») and unique table columns («تکراری مجاز نیست»), default sources «کد پرسنلی» and «شیفت پیش‌فرض». Needs the matching backend change (`forms.get_link_options` rows `{name, label, extra}` and `meta.reason`); the new lists are server-only and say so in the offline preview.
- Request print/PDF: values are printed as the screen shows them (Jalali dates, choice labels), with the rejection or return reason, decision comments and actor full names.
- Request detail: summary card plus three tabs «جزئیات | گردش کار | سوابق». The workflow tab lists every real step with its responsible person, referral and decision time; the history tab shows actors by full name. Empty attachments now read «پیوستی ثبت نشده است.». Needs the backend `stages` and `actor_name` fields (until then the old current-stage row is shown).
- Cartable: an older server that answers with the plain list no longer breaks the cartable (the partial-list notice is shown); the offline-preview wrapper now forwards the complete-list capability so the notice disappears when every page was fetched.
- Directive reminder: the time is sent with the device offset and converted to the organization time on the server; reminders are sent only while the server scheduler is running.
- Form builder: section presentation, collapsible sections, radio choices, date ordering and repeatable-table validation are supported at runtime.
- Ready HR request templates (settings → forms → create from template): traffic correction, salary advance, employment certificate, shift change, settlement, training, equipment delivery or return. Raw reusable forms only: applicant data comes from the signed-in user's Employee (`default_source`), no fixed approvers or workflow.
- New request: a bottom sheet with module, subgroup, search and row descriptions; offline rows without a real form show a message instead of opening a wrong form.
- Organization chart: employee photos load lazily and are cached per session.
- HR request templates now use the record sources: traffic correction picks the real attendance record and shows the recorded time, shift change uses shift types and excludes the user from the colleague list, training picks a scheduled training event, equipment return picks assigned assets without repeats, settlement shows the personnel code automatically.
- Organization workspace: native units (create, edit, move, safe delete with a dependency check first), visual chart report, Excel units sheet. Managing the structure now requires System Manager or HR Manager, matching the server.
- Organization: one employee can no longer be seated in two positions (checked before saving, and the picker hides employees seated elsewhere); the units list is cached for offline use and loaded apart from personnel; the visual report still renders when units fail to load; employee photos load at most four at a time; position history shows employee names; a template unit whose title already exists is matched to that unit; failures name their kind in Persian.
- Requires the backend change that accepts `designation` and `joining_date` as default sources (frappe-erp-next-2 PR #19).

## 0.28.0+49

Form builder (settings → forms): a complete rewrite of the form designer, plus the gaps found in a line-by-line audit against the spec.

- Forms list: requests / documents tabs, module grid with show more / less, search, per-form icon and colour, enable / disable with confirmation, view and edit from the card menu.
- Create form: blank or from a ready template (template icon, colour and description carried over), module required, inline title error.
- Designer: sections and fields with move / delete (the last section cannot be deleted), full-width and half-width fields, preview and print preview (A4 portrait / landscape), draft save, stable random ids, schema versions 1 and 2 with automatic migration of old forms.
- Field sheet: basic and advanced tabs; text, long text, number, amount, date (Jalali), live-clock time picker, single / multi choice with editable options that keep their ids, checklist, file attachment, system-linked fields, repeatable tables with columns and aggregates, computed fields.
- Formulas: calculator with + - × ÷, parentheses, constants, standard precedence, IF with lazy branches, ROUND, MAX, MIN, comparisons; evaluated identically in the app and the backend (shared test vectors).
- Runtime: the same form renders in preview and in request entry; offline-safe.
- Requires backend 0.16.0 and the formula functions of the backend change that follows it (frappe-erp-next-2 PR #17).

## 0.27.0+48

UI/UX and access fixes from the live role-based test of 0.26.2.

- Roles: administrative and write controls are hidden for roles that cannot use them (settings tiles, workflow create/operations, roles and organization management, personnel add/edit/access, daily report and communications); a Persian «no access» page replaces blank pages. The policy lives in one place (`lib/core/auth/capabilities.dart`).
- Persian everywhere: stage names, leave types, role names and codes, notification titles, home quick-action labels; Jalali dates and Persian digits for notifications, history, cartable, purchase request, counts and versions (a lint-style test forbids Gregorian text in the UI).
- Shared states: one error / empty / «coming soon» component, failure messages mapped per HTTP kind (no raw `ApiException`, no retry on forbidden), empty KPI cards hidden, dead rows shown as disabled with a «به‌زودی» badge.
- Cartable task detail: five-row summary, technical details collapsed, three equal decision buttons (approve / reject / return) with a mandatory reason, outcome-coloured timeline.
- Sync queue: full-width sync bar, named cards with Persian reasons, confirmed delete with undo, retry all.
- Forms: shared `AppTextField` / `AppSelectField` / `AppSwitchTile` in the role, office and leave forms; the base-setup page has a percentage progress and explained locks.
- Navigation: Back works from the reports tab, HR managers see the leave and attendance rows, the selected tab survives sync reloads, the workflow details dialog opens the designer, the login screen starts with an empty server field and a hint.
- Layout: clipped texts fixed, bottom buttons clear of the system bar, the workflow designer fits 320/390 px, 48 dp tap targets, WCAG-AA status colours, labelled form fields.
- KPIs: the home cards and the Settings system summary show live figures from `dashboard.get_home_summary` / `get_system_summary` (they were never called before); figures the user may not read are hidden.
- Security: the offline send queue lists and discards only the signed-in user's rows on the current server; server responses are capped (10 MB for JSON) and an oversized one is reported in Persian.
- User management: Settings → «مدیریت کاربران» opens the user-access screen (role chooser → users of the role → access editor), only for roles allowed to manage access.
- Forms: the request-type info step, voucher, organization position and party forms use the shared fields; Persian digits typed in numeric fields are normalised.
- States: vouchers, detail groups, chart template, party links, request types, organization and roles pages use the shared error / empty states; chart template names are Persian everywhere from one map.
- Requires backend 0.15.2.

## 0.26.3+47

- Signing in as an Employee-only user (or any user without office-management rights) no longer drops the app into the offline preview: the home opens the employee experience, or shows a clear Persian «no office access» page, and a forbidden office-status response is handled instead of crashing.
- Requires backend 0.15.0.

## 0.26.2+46

- The app remembers the server address and the signed-in session after it is closed, so users no longer have to re-enter them.
- The first-run setup card is hidden once the server reports the office as complete, and refreshes after sync.
- Dashboard quick actions and workflow tabs (dashboard, notifications, more) now open real destinations; reports show a clear "coming soon" page.
- Jalali dates for personnel, tasks, daily reports and notifications; Persian labels for status, priority, marital status, employment type and leave types in the preview data.
- Expired contracts show «منقضی»; offline leave requests get a proper title; workflow step counts match their designs; the offline organization chart shows preview data; local-only requests are reflected in the sync status.
- Settings → Human Resources opens for managers and Administrator who have no employee profile; a failed load shows a Persian reason instead of a blank page.
- Request-type editor: «ادامه» and the step chips work on system templates; missing fields are named.
- Role management and the organization chart parse the real server responses (they showed zero roles before); read-only server calls are never queued as offline writes (removes the false «نوشته ارسال نشده» notice).
- Setup status resolves from the server; the request picker lists the active server request types; offices page shows the correct empty text and a working top menu; server dates, genders, roles and stage types are shown in Persian/Jalali.
- Creating an office works: the chart template is sent with the values the server accepts, and a write that was queued offline is reported instead of leaving the form unchanged.
- The first-run setup card and the base-setup progress use the real setup status; module tiles without a backend yet show «به‌زودی»; sync-queue errors, greeting roles and workflow connector labels are in Persian; after signing out the login screen keeps the last server address.
- Requires backend 0.15.0.

## 0.26.1+45

- Fixes the release APK: it had no INTERNET permission and blocked plain-HTTP servers, so every sign-in failed with «ارتباط با سرور برقرار نشد». Release builds can now reach the server (debug builds were not affected).
- Adds a test that keeps the permission in the main Android manifest.
- Requires backend 0.15.0.

## 0.26.0+44

- Personnel: the single personnel detail page now also shows contracts, promotion, documents, manager and tenure, and recent activities.
- Offline and demo mode: workflow, request, dashboard and login flows work on the device without a session; local ids are never shown as employee codes.
- HR Manager screens open with read-only access.
- Merged the latest `main` (user access editor, workflow stage and end settings).
- Requires backend 0.15.0 (automatic actions, access assignments, HR read access).

## 0.25.3+43

- After a successful organization login, the app clears the remembered offline demo choice so the next launch does not reopen the demo/offline dashboard by mistake.
- Keeps the editable login server address fix and latest `main` workflow/offline updates.
- Requires backend 0.14.0.

## 0.25.2+42

- Merged the latest `main` workflow/offline updates into the test release.
- Keeps the editable login server address fix from 0.25.1+41.
- Requires backend 0.14.0.

## 0.25.1+41

- Login server address is editable again. Entering an address without a scheme, such as `91.108.140.180:8080`, is normalized to `http://91.108.140.180:8080` before signing in.
- Requires backend 0.14.0.

## 0.25.0+40

- Purchase, supply and leave requests are system templates served by the backend: shared request form, list and detail pages (status tabs, search, filters, files with thumbnails, comments, edit and cancel), the leave form with a live preview and balance panel, and quick actions on the employee home.
- The offline preview shows the three templates with demo requests that follow the mockups; the old client-side leave and purchase demo types are gone.
- The offline leave preview follows the server's rounding and messages.
- Requires backend 0.14.0 (`docs/api/request_templates.md`, `docs/api/leave_request.md`).

## 0.24.1+39

- Existing offline databases now migrate to schema v2 by adding the retry columns (`attempts`, `next_attempt_at`), so queued writes and status updates keep working on devices that already had a v1 database.
- Requires backend 0.13.1.

## 0.24.0+38

- Offline preview now includes a richer demo app: office dashboard figures, request/cartable samples, workflow notifications, employee home, attendance, HR rows, parties, and three preset document templates.
- Unified personnel file preview into the four-tab page and seeded 12 realistic personnel files with documents, contracts, attendance, leave, salary visibility rules, and history.
- Added MyInfo, employee self-service home, demo transfer, restored login/demo choice/logout flows, and safer offline queue behavior with retry/backoff and ownership guards.
- Queued offline writes now cover roles, organization chart, purchase, attendance and generic requests, with a send-queue screen and rejected writes kept visible.
- Requires backend 0.13.0.

## 0.23.0+37

- Offline preview (no server): document templates, stage exit routes and requests are saved on the
  phone, so the new screens can be tried now. Request types come from the workflows designed on the
  phone plus a sample «درخواست خرید (نمونه آفلاین)»; items, users and departments use sample data.
  A submitted request gets a local number (LOCAL-…), a details page and print/PDF. Nothing saved in
  the preview is sent to a server.

## 0.22.0+36

- Request flow from the home «ثبت درخواست»: pick the request type, a redesigned form (request info,
  item table, attachments), a success page with the request summary, and request details with a
  three-dot menu: edit before approval, print, PDF export, view workflow, cancel. Print and PDF are
  generated in the app with a QR code.
- «ایجاد سند» (home) opens document templates: custom and ready templates and a four-step wizard
  (base info, fields, mapping each field to a fixed, request, user, company or system value,
  settings).
- Stage settings per type: «وظیفه کاربر» (stage form, responsible role or org unit, all members or
  one person), «تأیید / رد» (role picker with «مدیر مستقیم», decisions, exit route per decision) and
  «اقدام خودکار» (create a document from a template, change status, send a notification; success
  and error routes).
- Settings: «اشخاص و شرکت‌ها» became «گردش کار» and opens the workflow form, then the designer.
- Request type builder: step 3 now previews the built form instead of the workflow summary.
- Personnel file opens from data saved on the phone when the server is unreachable or older.
- Requires backend 0.12.0.

## 0.21.0+35

- Personnel file («پرونده پرسنلی») redesigned: compact header with the real employee code, summary
  cards (unit, manager, employment type, start date, current contract, document status), recent
  activity with clear titles, and Jalali dates everywhere.
- Personnel information sections: personal (with emergency contact and education), organizational
  (with direct manager), employment, contracts (with signed copy), salary and benefits, attendance and
  leave.
- Documents with category, number, expiry and validity status; history timeline (joining,
  promotions, contracts, salary changes).
- HR can add contracts, record promotions, and edit marital status, blood group, emergency contact,
  branch, direct manager, probation and contract dates.
- Employee panel: users who are only employees now land on their own home (greeting, date, quick
  actions, announcements) with خانه · کارتابل · درخواست‌ها · مکاتبات · بیشتر, «اطلاعات من», and
  check-in/out.
- Requires backend 0.11.0.

## 0.20.0+34

- Settings dashboard matches the design: compact status and quick-action cards, header with
  office selector, logo and notifications.
- Dates on the settings dashboard are Jalali (e.g. «پنجشنبه ۲ مهر ۱۴۰۵»), from a shared helper.
- «انواع درخواست» opens a request types list and a four-step builder: general info (name,
  short title, description, category, icon, status, visibility), request form (base fields,
  custom fields with ordering, field editor with technical name, default value, help text,
  required and options), workflow, and access roles.
- New request form field types: multi choice, user, department and item table (item, quantity,
  unit), with search pickers backed by ERPNext; builder default values are applied.
- Requires backend 0.10.0.

## 0.19.0+32

- Added per-stage deadlines, reminder timing, escalation roles, and optional reassignment.
- Added due and overdue states to workflow inbox cards.
- Added an hourly Frappe scheduler for one-time reminders and escalations.
- Added an overdue offline sample for serverless mobile validation.

## 0.18.0+31

- Added in-app workflow notifications and an unread badge.
- Added all/unread filters, read state, and navigation to workflow tracking.
- Added persistent offline notification previews for serverless mobile testing.
- Connected assignment, approval, rejection, completion, and correction events to Frappe notifications.

## 0.17.0+30

- Added separate received and sent workflow views with current-stage tracking.
- Added workflow instance details, assignees, document reference, and activity timeline.
- Added initiator assignment for reliable return-to-requester correction routes.
- Kept sent-request tracking available in the explicit offline preview mode.

## 0.13.0+19

- Added ASOUD-styled review and approval task details with read-only data from prior stages.
- Added mandatory return reasons, preserved correction data, and persistent offline return testing.
- Added safer multi-assignee rejection and return behavior with complete activity history.

## 0.12.0+18

- Added safe workflow conditions based on ERPNext document fields or prior form responses.
- Added explicit true/false branches to the mobile workflow designer.
- Added persistent offline routing for urgent and normal test scenarios, including condition history.
- Allowed startup to enter a clearly labelled local preview dashboard when ERPNext is unavailable.

## 0.11.0+17

- Added dynamic task forms, persistent on-device drafts, attachments, and local action history.
- Added explicit local-only state so offline actions are not mistaken for ERPNext success.
- Added server contracts for task details, drafts, final responses, attachments, and return-for-correction.

## 0.10.0+16

- Added role, department, and specific-employee assignment for workflow stages.
- Added the personal workflow inbox with guarded offline preview support.
- Connected task completion and rejection to the ASOUD workflow runtime API.

## 0.9.1 — Persistent initial setup

- Connected office creation, company accounting settings, and enabled office roles to ASOUD API v1.
- Added company-scoped setup recovery and startup routing to the first incomplete step.
- Added loading, API failure, retry, and duplicate-submit protection to the setup flow.

## 0.9.0 — Accounting reports

- Added live trial balance with opening, period, and closing columns.
- Added general and subsidiary ledger views with running balances.
- Added company, date, account, and optional party filters.
- Connected all reports to ERPNext GL Entry through ASOUD API v1.

## 0.8.1 — Analyzer hotfix

- Wrapped voucher row disposal in a block to satisfy Flutter lint rules.

## 0.8.0 — Double-entry accounting vouchers

- Added live voucher list and shared create/edit form.
- Added dynamic debit and credit rows with client-side balance validation.
- Added draft and submit-for-approval actions.
- Connected vouchers to the ASOUD ERPNext API.

## 0.7.1 — Analyzer hotfix

- Moved the account-detail mapping import before repository declarations.
- Restored compatibility with Dart analyzer and Flutter CI.

## 0.7.0 — Floating details and parties

- Added live floating-detail list and creation flow.
- Added shared individual/organization party form.
- Added multiple simultaneous party roles.
- Added Customer and Supplier synchronization with ERPNext.
- Added ledger-to-detail-group mapping screen.
- Added BLoC validation and repository tests.

## 0.6.0 — Live chart of accounts

- Connected the account tree to the ASOUD ERPNext API.
- Replaced sample parent choices with live ERPNext accounts.
- Added backend preview for the next available account code.
- Connected create and update forms to the repository.
- Added loading, empty, retry, saving, and API failure states.
- Kept floating details outside native ERPNext Account creation.

## 0.4.1 — Automatic account codes

- Clarified backend-generated codes for every account level.
- Account forms now describe pattern-based group/general/ledger/detail codes.

## 0.4.0 — Checkpoint 04

- Added one shared create/edit account form.
- Added parent validation for group/general/ledger/detail levels.
- Added automatic code generation switch.
- Added debit/credit/both account nature.
- Added in-page floating-detail guidance.
- Connected create and edit actions from the account tree.
- Added BLoC tests for account form validation.

## 0.3.0 — Checkpoint 03

- Fixed accrual accounting as the system basis.
- Added the main ERP dashboard with colored module icons.
- Kept route sales as an independent ERP module.
- Added the accounting module home.
- Added Iranian group/general/ledger/detail account hierarchy.
- Added an expandable chart-of-accounts screen.
- Added ERPNext Account repository mapping.
- Added chart-of-accounts BLoC tests.

## 0.2.0 — Checkpoint 02

- Added Iranian base accounting setup flow.
- Added selectable cash/accrual accounting basis.
- Added selectable rial/toman display unit.
- Added Persian fiscal-year start month.
- Added Iranian chart-of-accounts templates.
- Added initial role selection.
- Added reusable Frappe REST client.
- Added ERPNext Company model and repository.
- Added BLoC tests for base setup selections.

## 0.1.0 — Checkpoint 01

- Initialized Flutter feature-first architecture.
- Added BLoC office setup flow.
- Added personal/legal office selection and shared form.
# 0.5.1

- اصلاح `AsoudApiResponse.parse` به factory constructor سازگار با generic type در Dart

# 0.5.0

- افزودن parser استاندارد قرارداد API اختصاصی ASOUD
- افزودن متد `callAsoudMethod` برای بازکردن پاسخ‌های Frappe
- افزودن تست موفقیت و خطای قرارداد API
# 0.19.1+33

- داشبورد HR در نبود سرور با داده محلی یا حالت خالی قابل استفاده باز می‌شود.
- مدیریت اشخاص به فهرست قابل مشاهده و ویرایش تبدیل و پرسنل با HR یکپارچه شد.
- تنظیمات پایه به شش ماژول مرتبط تفکیک و کارت مستقل مدیریت اشخاص حذف شد.
- از ترکیب قالب پیش‌فرض سرفصل‌ها با کدینگ دستی جلوگیری شد.
- حذف امن سرفصل و نمایش پلکانی گروه، کل، معین و تفصیلی اضافه شد.
