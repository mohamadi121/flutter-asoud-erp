# پرونده و سوابق پرسنل | ASOUD-ARCH-04

| بخش | قابلیت Flutter | سازگاری |
| --- | --- | --- |
| اطلاعات ایرانی و فردی | فرم متمرکز هویت، خانواده، نشانی و تماس اضطراری. توضیحات خانواده با `Employee.family_background` ثبت می‌شود. | پروندهٔ قدیمی که فیلد تازه را ارسال نکند، همان فرم سازگار را دارد. فیلدهای ساختاریافتهٔ ایران در همان پروفایل موجود خوانده می‌شوند. |
| اطلاعات استخدامی | تاریخ آغاز، نوع استخدام، تاریخ برنامه‌ریزی‌شدهٔ تأیید، تأیید نهایی و تاریخ خاتمه از فیلدهای استاندارد خوانده و در صورت مجوز ویرایش می‌شوند. | ثبت تاریخ پایان به‌تنهایی مجوزها یا چرخهٔ خروج را تغییر نمی‌دهد. |
| تحصیلات | مشاهده، افزودن، ویرایش و حذف یک ردیف استاندارد. انتخاب مقطع از فرادادهٔ سرور و سال با حفظ مقدار عددی ارسال می‌شوند. | روی قرارداد قدیمی، دادهٔ مجاز پرونده همچنان خواندنی است. |
| سوابق کار قبلی | مشاهده، افزودن، ویرایش و حذف یک ردیف. تماس و نشانی کارفرمای پیشین در خواندن زندهٔ همان بخش می‌آیند. | حقوق کارفرمای قبلی در API و رابط دیده نمی‌شود و ویرایش ردیف آن را تغییر نمی‌دهد. |
| بیمه | نمایش و ویرایش مجاز بیمه‌گر، شماره، نوع، وضعیت و بازهٔ پوشش. تاریخچهٔ تغییر وضعیت از Version بومی نمایش داده می‌شود. | بر روی سایت پیش از نصب فیلدهای افزونه، بیمه‌گر و شماره طبق قرارداد قبلی در دسترس می‌مانند. |
| کارگاه بیمه | نمایش منبع مؤثر و ویرایش جداگانهٔ تنظیمات شرکت یا شعبه در صورت ارائهٔ مجوز. | کدها با صفرهای ابتدایی ذخیره و در سطح شرکت یا شعبه نگهداری می‌شوند. تنظیم شعبه در صورت ثبت، به‌صورت یک بسته بر تنظیم شرکت اولویت دارد. |

سوابق و بیمه فقط از سرویس زنده و در دامنهٔ شرکت و نشست درخواست می‌شوند. تغییر یک ردیف سابقه به سایر ردیف‌ها تسری ندارد. خطای نسخهٔ سرور فرم را متوقف می‌کند و بازخوانی، تغییرات کاربر را برای بررسی دوباره حفظ می‌کند. حذف یک ردیف پس از تأیید صریح انجام می‌شود.

## بازبینی

مدل‌ها و رابط پرونده برای پاسخ‌های قدیمی و جدید در مجموعهٔ انتخابی Flutter بررسی شدند. آزمون‌های ویرایش و حذف ردیف تحصیلی، دخالت نداشتن شرکت/بیمه‌گر در تغییر کد کارگاه، و حفظ داده‌های خواندنی نمای خود در `test/features/hr/personnel_file_modules_test.dart` و `test/features/employee/my_info_page_test.dart` قرار دارند.

اجرای انتخابی Flutter با ۵۷ آزمون موفق پایان یافت و `flutter analyze --no-pub` بدون خطا بود.


## HR final consistency

HR home consumes server `access`/`office_roles`; office changes recreate dependent state and live statistics are never invented. Registration falls back only to an explicit legacy capability/version, while the separate incomplete-profile action stays available. Department choices reuse OrganizationRepository, completion uses `completion_missing`, and list sorting uses names/personnel numbers.

Attendance uses server `day_filter` before paging, `partial_metrics` for each total, and the same daily metrics in self-service. Selected request dates are cleared with context changes. Pending check-ins are read from the existing user/server/office-scoped mutation store and deduplicated against receipts; no parallel queue/cache is added. OrganizationInlineEditor, native dossiers, private photo cache and existing manual/request forms remain in use. No local tests/analyze/build were run for this change by user instruction.
