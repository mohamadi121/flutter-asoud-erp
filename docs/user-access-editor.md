# کارتابل دسترسی و مدیریت کاربران

## کارتابل دسترسی

الگوها در «پروفایل‌های دسترسی» دفتر جاری ساخته می‌شوند. پروفایل محافظت‌شده مدیر کل از `list_profiles.admin_profile` می‌آید و در فهرست الگوهای قابل تخصیص قرار ندارد. جدول مدیر کل تمام اسناد و اقدامات عملیاتی اعلام‌شده از سرور را با تیک قفل‌شده نمایش می‌دهد. چیدمان سفارشی دفتر نباید سطری از این جدول را مخفی کند. کاربر عادی، اولین ورود یا نقش قدیمی مدیر سیستم به‌تنهایی چنین اختیاری ایجاد نمی‌کند.

در یک پروفایل معمولی، مجوز هر سند فقط در محدوده عملیات واقعی همان سند قابل تغییر است. برای مدیر تفویض‌شده، فهرست `editable_actions` حدود ویرایش او را مشخص می‌کند. امکانات آماده‌نشده وضعیت «در حال توسعه» دارند. مجوزهای قبلی آن‌ها حفظ می‌شوند.

دبیرخانه یک بخش دارد. تنظیمات، دسترسی به مکاتبات، عملیات و کنترل و نظارت در همان بخش باز می‌شوند. مشاهده پیوست و دریافت آن مستقل‌اند. انتخاب یک اقدام، پیش‌نیازهای اعلام‌شده در `requires` و `requires_grants` را هم در پیش‌نمایش قرار می‌دهد. اگر پیش‌نیازی قابل واگذاری نباشد، هیچ بخشی از این تغییر ثبت نمی‌شود. ابتدا باید تیک عملیات وابسته را برداشت و سپس مجوز پایه را حذف کرد. شرایط محرمانگی، عضویت و وضعیت نامه هنگام اجرا نیز کنترل می‌شوند.

قالب اکسل ستون ششم «مجوز تخصصی» و راهنمای پیش‌نیازها را دارد. عناوین نامعتبر یا مبهم پیش از ورود رد می‌شوند. قالب پنج‌ستونی قدیمی برای مجوز سند همچنان قابل استفاده است. ورود دسته‌ای پروفایل کسی را خودکار صاحب دسترسی نمی‌کند.

## مدیریت کاربران

۱. از فهرست واحدهای واقعی دفتر، وضعیت و پروفایل استفاده کنید. سرور پیش از صفحه‌بندی فیلترها را اعمال می‌کند. وضعیت «نیازمند بازبینی دسترسی» برای موارد ناسازگار است.

۲. در ایجاد حساب، انتخاب یک پروفایل شامل تمام مجوزهای سند و اقدامات تخصصی همان نسخه است. پیش از صدور دعوت، نتیجه ساخت حساب بررسی می‌شود. برای تعریف مستقل مجوز سند، «بدون پروفایل» را انتخاب کنید. اتصال حساب موجود، هویت را پیوند می‌دهد. برای حساب قدیمی واجد شرایط، مدیر کل می‌تواند پس از بازبینی یک تخصیص خالی ایجاد کند.

۳. انتخاب پروفایل در تب دسترسی‌ها پیش‌نمایش سرور را با `get_account` آماده می‌کند. پس از تأیید تغییرات، `save_account_access` همان عملیات، نسخه پروفایل، نسخه حساب و مجوزهای بازبینی‌شده را می‌فرستد. تغییر صرف نام پروفایل مجاز نیست. با انصراف، وضعیت ذخیره‌شده باقی می‌ماند.

۴. «به‌روزرسانی کپی» و «لغو کپی» مجوزهای اختصاصی شخص را حفظ می‌کنند. «پاک‌کردن همه مجوزهای افزوده این دفتر» هر دو سهم را حذف می‌کند و بازبینی جداگانه می‌خواهد. تغییر الگو به‌خودی‌خود کپی قبلی افراد را عوض نمی‌کند.

۵. در تب دسترسی‌ها، مجوزهای اجرایی، محدودیت اسناد، منشأ و سابقه تغییرات را ببینید. نسخه قدیمی کپی با اتصال ناسازگار فرق دارد. موارد نامشخص باید بازبینی شوند. بازنویسی گروهی و خودکار انجام نمی‌شود.

## قرارداد اجرا

همه درخواست‌ها از مسیر برخط `asoud_erp.api.v1.access_profiles` و همان مخزن داده مدیریت دسترسی ارسال می‌شوند. اعطای مجوز در صف آفلاین ذخیره یا بازپخش نمی‌شود. برای بررسی انتشار، یک دفتر دوم، حساب فاقد پرونده، پروفایل شامل فرم و سند، لغو کپی با مجوز مشترک، تداخل نسخه و لغو مجوز فرم غیرفعال را نیز کنترل کنید.


## Designated site administrator contract (2026-12-30)

Administrator identity is the server `site.admin` permission, never a displayed
System Manager role label. Existing checked action keys decide operational menus;
`setup.structure` and `office.create` are real server grants. Personal profile
completion is no longer a prerequisite for administrator setup/login routing.

The protected catalog and selected-account view consume `effective_grants`,
`effective_actions`, `permission_gaps`, `action_gaps` and `access_consistent` from
the matching backend. The checked controls remain read-only. Opening an account
calls `get_account(company, user=...)` for that exact administrator, including one
without Employee; it does not substitute the currently signed-in administrator.
The directory's `all_offices` selector fetches each office's catalog/forms afresh.

The existing access page contains the system-owner/administrators panel, including
explicit designation, reasoned owner transfer/revocation and native-grant sync.
It is reachable during first-office setup and from existing office/settings menus.
A company-less entry loads only site administration until an office is selected.
The backend keeps the primary/last-active-admin constraints authoritative.

Repository calls reject responses whose server/user/office generation changed.
Administrative route content is removed on authority changes, including profile,
account, catalog and Excel views. Unauthorized data is cleared; temporary failures
are displayed without re-enabling editing on stale account data.

Deploy the paired backend and its site_admin_ownership migration first. Existing
installs must explicitly establish primary ownership; no actual account was
selected or changed as part of this source-only work. No tests, builds, analyzer,
lint, migration or CI run was performed. Static review is not runtime validation.
