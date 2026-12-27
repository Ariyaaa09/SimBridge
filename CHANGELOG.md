# Changelog

## 2.6.1 — 2026-12-28

- iPhone: Copy and Paste on the Keypad as in Phone: holding the place above the keys opens iOS's own menu, also while
  nothing is typed (until now only a gap the width of a space could be held). Paste takes the number or carrier code out
  of a longer text, and * and # stay.
- iPhone: the status of the Android phone moved from the Keypad to the card on top of Settings. The Keypad names the SIM
  above the number, as an iPhone with two SIMs does; a tap changes it. Only while the phone is out of reach it says that.
- iPhone: with two SIMs and none set as the default on the Android phone, the question which SIM to use is asked on the
  iPhone, not on the Android phone's screen.

## 2.6.0 — 2026-12-27

- iPhone: a call with somebody who has no poster shows the owner's wallpaper, blurred, as the iPhone's own calls do, in
  place of the violet. iOS lets no app read the wallpaper: its photo is chosen once in Settings › Call Background, where
  Use My Wallpaper goes back to the violet. Only the blurred picture is kept, on the iPhone.
- Shortcuts: the action Set Call Background takes a photo.
- iPhone: conversations can be pinned: up to nine circles on top of Messages with the newest unread text in a bubble. A
  swipe, holding a conversation or Edit › Edit Pins pins it; in Edit Pins a finger moves them.
- iPhone: a conversation's name opens a page as in Messages: call, the numbers, the contact card, Hide Alerts, Block, and
  Backgrounds.
- iPhone: a background for each conversation: a photo in four styles, or a drawing that moves: silk in two colours, a sky
  (seven of them), water, an aurora. Only this iPhone shows it. It stands still with Reduce Motion or Low Power Mode.
- iPhone: the search of Messages no longer holds up typing: it works beside the screen and folds every text only once. The
  people come first, then the texts with the words in them. The list of conversations is worked out once per change.
- iPhone: holding a favourite's card on Calls opens that card's menu; with several cards it could be another one's.

## 2.5.0 — 2026-12-26

- iPhone: posters as the iPhone makes them (a contact's Edit › Photo › Poster › Customize). The person is found in the photo,
  on the iPhone itself, and stands before their name (Depth Effect). One finger swipes through nine styles: Natural,
  Gradient Backdrop, Seamless Background, Seamless Background Mono, Overprint, Studio, Black & White, Duotone and Color
  Wash, each with its colour; two fingers move and scale the photo. A tap on the name opens Font & Color. Extend Poster goes
  on above the photo's upper edge, Solid Background leaves only the colour behind the person.
- iPhone: in a call the poster fills the screen with the name in its own letters behind the person; the contact's card and
  the favourites show it too. Pictures from before stay as they are until Customize is opened.

## 2.4.0 — 2026-12-26

- iPhone: Messages has the iPhone's filter menu: Messages, Spam, Recently Deleted, Unread, Drafts and Manage Filtering.
  Advertising from senders who are not in the contacts goes to Spam without a notification; codes, bank texts, orders and
  people one knows stay. Not Spam and Move to Spam correct it, Manage Filtering switches it off.
- Deleted texts stay on the iPhone for 30 days (Recently Deleted); Recover puts them back on both phones.
- iPhone: the favourites stand on top of Calls as cards; a tap calls. Edit › Edit Favorites orders, adds and removes them.
- iPhone: Siri calls with the name Bridge: "Hey Siri, Bridge Ali".
- iPhone: a missed call's notification has Call Back and Message.
- iPhone: More › Record Call records both sides of a call. The recordings stay on the iPhone (Calls › filter › Call
  Recordings, and on the contact's card).
- From REGISTER 1.3.8–1.4.0: a reply from a bulk text's conversation goes to its person only (Android keeps such a text in
  one conversation for everybody); texts read on the iPhone are marked read on the Android phone one by one; a text opened
  from the Android phone's notification loses its notification on the iPhone; read texts' notifications leave the iPhone;
  after a restart of Android's system services the call helper starts afresh (the caller was heard 3 s late).
- Android: the link log says how many texts read on the iPhone were marked read.

## 2.3.2 — 2026-12-25

- iPhone: Speaker, iPhone and the headphones in a call's Audio menu take effect. With headphones playing and the iPhone's own
  microphone in use iOS ignored the choice. The app now checks where the sound went, asks again and, if need be, leaves the
  headset out of the call until it is picked again. A choice made while the call is still dialing counts too.
- iPhone: the round buttons no longer come apart into two circles or move while they are used.

## 2.3.1 — 2026-12-24

- Android: a call taken on the iPhone is no longer heard from the Android phone. On Qualcomm phones like the Xiaomi 12 Lite
  the earpiece only went to its lowest step; now it is muted in the audio hardware, as on Samsung's Qualcomm phones, and
  the loudspeaker is switched off. Should that mute also silence the call for the iPhone, it is lifted within seconds.
- A text that came after the newest one was deleted on the Android phone could go unnoticed, because Android gives it the
  deleted one's number.
- Android: looks for new texts and calls once a minute as well, should the phone hold back the news of them, and starts to
  listen for them as soon as the permission is given.
- Android: the link log says when a new text or missed call was noticed, whether it was sent and whether the iPhone answered.

## 2.3.0 — 2026-12-24

- Texts and missed calls reach the iPhone while its app is in the background or closed. When the iPhone had no session,
  a new text or a missed call did not call it, and with its screen off the Android phone slept through the timers that
  bring the iPhone back: everything waited until the iPhone app was opened. Now the end of a session, a text, a missed
  call and a ringing call keep the Android phone awake for up to three minutes and call the iPhone (a wake notification,
  a fresh Bluetooth link, the wake beacon), and an alarm looks again every 10 to 30 minutes.
- A session iOS dropped without the Android phone knowing is found out by the next text or call: no answer to its wake
  ends it, and the iPhone is called for a new one.
- iPhone: asks iOS for the time a new session and its first sync need when it is woken in the background.
- iPhone: missed calls and texts of the last day are notified when they come with a sync (it was 10 minutes and 6 hours);
  an older missed call says when it was.
- iPhone: asks once to switch on "Work when the app is closed", and says so when a permission for it is missing.
- iPhone: Settings › Require Face ID. Calls ring and are answered without it.
- The wake beacon has another number every week, so nobody can follow the Android phone by it. Both apps must be 2.3.
- Android: every version from this one on is signed with the same key and installs over the one before.

## 2.2.0 — 2026-12-23

- iPhone: a contact's card shows the last call with them (which way, when, how long), and Call History opens all of them.
  A row in Calls opens the card on the same screen, as Phone does, with the number of that call marked.
- iPhone: pictures for people (Edit › Add Photo): a photo from the library, moved and scaled in the circle, with a tone,
  as avatar and as full-screen poster; or letters or an emoji on a colour. They show on the card, in the lists, in
  notifications and on the call screen, and stay on the iPhone. With "Copy contacts to this iPhone" on, the copies carry
  them too.
- iPhone: the buttons of the call screen have the size, the clear glass and the icons of Apple's.
- iPhone: the contact editor is laid out like the one in Contacts, and sends nothing to the Android phone when only the
  photo changed.
- Android: the fix described under 2.1.3 (which was not released by itself).

## 2.1.3 — 2026-12-23

- Android: on phones like the Xiaomi 12 Lite the iPhone's voice could go into a route that Android accepts but the call
  never hears, and later calls then began with it. That route is no longer used there; if the working one gets stuck, it
  is opened again. Nothing changed on the iPhone.

## 2.1.2 — 2026-12-23

- iPhone: the keypad's star and hash are as bright as the digits; a long number in Messages is no longer cut short by the
  SIM's name.

## 2.1.1 — 2026-12-23

- iPhone, closer to Apple's own screens: larger, bolder keypad at the same height, with the dark green call button; a clear
  glass circle, violet boxes and a white Edit on contact cards; in Messages the unread dot is at the edge, the rows have
  Apple's height, and the SIM's name is small beside the time.
- Nothing changed on Android: 2.1.0 there works with this version.

## 2.1.0 — 2026-12-23

- The iPhone app can keep working after it is swiped away (Settings › Work when the app is closed). While the iPhone has
  no link, the Android phone sends an iBeacon; iOS starts the closed app for it and the link comes back. Needs Location
  set to Always with Precise Location, and this version on both phones.
- iPhone: the name under the icon is Phone (the language files still said SimBridge).

## 2.0.1 — 2026-12-22

- Android: on the Xiaomi 12 Lite the phone's own microphone stays out of bridged calls (its uplink cannot be checked,
  so the mute used to be undone after a few seconds).

## 2.0.0 — 2026-12-22

- SimBridge, a personal build on REGISTER 1.3.7 (MIT).
- iPhone: the system typeface and bars; Recents, Keypad, Contacts, contact card and call screen laid out like the
  iPhone's own apps; keypad tones; redial; Add Number; a letter index in Contacts; details for unknown callers.

## Unreleased

## 1.3.7 — 2026-12-10

- آیفون: «پاسخ» دوباره کار می‌کند. در تماس ساعت ۱۷:۳۶ (۱۰ دسامبر) سرویس تماس آیفون تماس را نشان داد ولی «پاسخ» نه از صفحهٔ قفل و نه از داخل REGISTER به برنامه نرسید؛ بررسی هر ۳ ثانیهٔ نسخهٔ ۱.۳.۶ هم چیزی ندید، چون با یک درخواست خالی انجام می‌شد که آیفون آن را پیش از بررسی رد می‌کند. حالا:
  - هر تماس ورودی (وقتی تماس دیگری نیست) روی یک اتصال تازه به سرویس تماس آیفون زنگ می‌خورد؛ اتصال کهنه دیگر استفاده نمی‌شود.
  - بررسی هنگام زنگ با یک درخواست واقعی انجام می‌شود و اگر سرویس جواب ندهد، تماس روی اتصال تازه دوباره زنگ می‌خورد.
  - «پاسخ» در صفحهٔ خود REGISTER اگر ظرف ۲ ثانیه از سرویس تماس آیفون رد نشود، مستقیم به اندروید فرستاده می‌شود و تماس با صدا روی اتصال تازه برمی‌گردد.
- اندروید (گلکسی A73 و سامسونگ‌های کوالکام): گوشی اندروید در تماس واسطه‌شده کاملاً بی‌صدا می‌شود (قطع صدای گوشی از سازندهٔ اصلی ۱.۳.۷)، و بی‌صدا کردن میکروفون REGISTER مثل قبل می‌ماند؛ هر دو هر ۱۵۰ میلی‌ثانیه دوباره اعمال می‌شوند تا One UI آن‌ها را برنگرداند.

تازه‌های نسخه‌های ۱.۳.۶ تا ۱.۳.۸ سازندهٔ اصلی:

- صدای تماس آیفون نرم‌تر و تمیزتر: جاهای خالی صدا با صدای خود گوینده پر می‌شوند (به جای وزوز ۱۰۰ هرتزی) و کمتر پیش می‌آیند.
- اتصال L2CAP: بستهٔ تکراری یا خراب دیگر کل اتصال را قطع نمی‌کند؛ اندروید وضعیت تماس‌ها را دوباره می‌فرستد و آیفون اگر تماس هنوز زنگ بخورد دوباره پاسخ می‌دهد.
- اندروید، روش خودکار ارسال صدا: اگر صدای شما به تماس نرسد، وسط تماس روش بعدی امتحان می‌شود و دفعهٔ بعد همان روشِ موفق اول می‌آید.
- «سیم‌کارت پیامک‌ها» در اتصال › پیام‌ها؛ پاسخ با همان سیم‌کارتی می‌رود که پیام با آن رسیده.
- گوشی‌هایی که صدای ارسالی را دوباره ضبط می‌کنند (پژواک صدای خودتان) شناخته و صدایشان کم می‌شود.
- صفحه‌کلید آیفون: نگه داشتن دکمهٔ پاک کردن کل شماره را پاک می‌کند.
- گوشی‌های کوالکامِ روت‌شده (Magisk): اصلاح صدای تماس در تنظیمات اندروید.

## 1.3.6 — 2026-12-06

- آیفون: اگر سرویس تماس آیفون وسط زنگ از نو شروع شود، دکمهٔ «پاسخ» صفحهٔ تماس آیفون کار نمی‌کرد و فقط صفحهٔ خود REGISTER جواب می‌داد. حالا هر ۳ ثانیه هنگام زنگ بررسی می‌شود و در این حالت تماس روی صفحه‌ای که کار می‌کند دوباره زنگ می‌خورد.
- آیفون: اگر اندروید بعد از «پاسخ» هنوز زنگ بخورد، پاسخ تا ۳ بار دوباره فرستاده می‌شود.
- اندروید: پاسخ دادن دیگر منتظر آماده شدن صدای تماس نمی‌ماند.
- گزارش اتصال می‌گوید پاسخ از کدام صفحه زده شد و اندروید با آن چه کرد.

تازه‌های نسخهٔ ۱.۳.۵ سازندهٔ اصلی:

- صدای «بوق انتظار» فقط وقتی پخش می‌شود که تلفن طرف مقابل واقعاً زنگ بخورد.
- تماسی که از آیفون قطع شد، با برگشتن دیر اندروید دوباره باز نمی‌شود.
- تغییر سرویس‌های بلوتوث اندروید (از هر برنامه‌ای) دیگر اتصال را چند بار پشت سر هم قطع و وصل نمی‌کند.
- هنگام پیدا کردن گوشی اندروید «در حال جست‌وجو…» (نارنجی) نشان داده می‌شود، نه «خارج از دسترس».
- پیامک فرستاده‌شده همراه وضعیتش در گفتگو دیده می‌شود.
- آیفون: انتخاب سیم‌کارت تماس‌ها (پیش‌فرض گوشی، یک سیم‌کارت، یا هر بار بپرس).
- اندروید: تنظیمات › روش ارسال صدا.

## 1.3.5 — 2026-12-05

تازه‌های نسخهٔ ۱.۳.۴ سازندهٔ اصلی:

- زنگ و صدای تماس جلوتر از همگام‌سازی پیامک‌ها فرستاده می‌شوند (همگام‌سازی هنگام شروع تماس کمی صبر می‌کند).
- اتصال بلوتوث پایدارتر: شلوغی بلوتوث یا یک تأیید جاافتاده دیگر کل اتصال را قطع نمی‌کند.
- اگر خواندن پیامک‌ها، تماس‌ها یا مخاطبین در اندروید یک بار خطا بدهد، فهرست‌های آیفون پاک نمی‌شوند.
- آیفون: تایپ در گفتگو روان‌تر شد (دیگر کل گفتگو هنگام تایپ دوباره کشیده نمی‌شود).
- اندروید: با خاموش بودن «صفحهٔ تماس روی اندروید»، هنگام زنگ فقط اعلان می‌آید.
- پیدا کردن بهتر کدهای یک‌بارمصرف در پیامک‌ها.
- آیفون: «آزمایش اولین تماس» در بخش اتصال.
- آیفون با جدیدترین Xcode ساخته می‌شود تا در iOS 26 و 27 ظاهر جدید سیستم را داشته باشد.

## 1.3.4 — 2026-12-05

- آیفون: تماسی که جواب داده یا رد نمی‌شد و زنگش قطع نمی‌شد درست شد. علت: سرویس تماس آیفون در پس‌زمینه از نو شروع شده بود و ارتباط برنامه با آن از کار افتاده بود. حالا پیش از هر زنگ بررسی و در صورت نیاز از نو آماده می‌شود؛ اگر وسط زنگ پیش بیاید، با زدن «پاسخ» خودش درست می‌شود و با قطع کردن، علامت تماس بالای صفحه هم پاک می‌شود.
- کدهای اپراتور: «کد قبلی هنوز منتظر جواب است» دیگر نمی‌ماند؛ هر کد حداکثر ۴۰ ثانیه منتظر جواب می‌ماند. پیام‌های خطا فارسی شدند.
- صفحه‌کلید آیفون: بعد از گرفتن شماره یا کد، شماره پاک می‌شود.
- استیکر به متن پیام اضافه می‌شود و همراه همان پیامک می‌رود، نه جدا.

## 1.3.3 — 2026-12-04

تازه‌های نسخهٔ ۱.۳.۳ سازندهٔ اصلی به REGISTER اضافه شد:

- رفع کرش وسط تماس: بسته‌های بلوتوث دیگر از ۵۱۲ بایت بزرگ‌تر نمی‌شوند (گوشی A54 وسط تماس کرش می‌کرد).
- اندروید: اگر باز کردن کانال اتصال (L2CAP) شکست بخورد، چند بار دوباره امتحان می‌کند.
- آیفون: بعد از افتادن به اتصال کندتر (GATT)، چند دقیقه بعد دوباره اتصال سریع را امتحان می‌کند (هیچ‌وقت وسط تماس).
- آیفون: کدهای اپراتور (مثل *100#) از صفحه‌کلید با نمایش جواب و امکان پاسخ دادن.
- آیفون: ردیف «N خوانده‌نشده · همه خوانده شد» بالای پیام‌ها.
- آیفون: «کپی مخاطبین به این آیفون» (اختیاری، پیش‌فرض خاموش): مخاطبین اندروید در گروه REGISTER مخاطبین آیفون.
- گوشی‌هایی که فرستادن صدای میکروفون را پشتیبانی نمی‌کنند، دیگر میکروفون آیفون را بیهوده نمی‌گیرند.
- نشان دادن تماس‌ها در «اخیر» برنامهٔ تلفن آیفون مثل قبل پیش‌فرض خاموش ماند.

## 1.3.2 — 2026-12-03

- اندروید: هنگ کردن و «REGISTER isn't responding» هنگام رسیدن یا فرستادن پیامک برطرف شد (بررسی پیامک تازه دیگر کار اصلی برنامه را منتظر نمی‌گذارد).
- اندروید: اگر اندروید برنامه را ببندد (هنگ، خطا یا کمبود حافظه)، علتش بار بعد در گزارش ثبت می‌شود.
- آیفون: بعد از قطع اتصال، دیگر منتظر باز کردن برنامه نمی‌ماند و گوشی اندروید را در پس‌زمینه پیدا می‌کند (پیام اشتباه «دور شدید» کنار گوشی).
- آیفون: اعلان «دور شدید» بعد از ۳۰ ثانیه قطعی می‌آید، نه ۱۵.
- آیفون: گفتگوهای خیلی بلند (پیامک بانک) خالی نمی‌مانند؛ تازه‌ترین پیام‌ها نشان داده می‌شوند و «پیام‌های قبلی» بقیه را می‌آورد.
- آیفون: بعد از هر وصل شدن، تماس آیفون (CallKit) بررسی و در صورت نیاز از نو آماده می‌شود تا دکمهٔ رد تماس همیشه کار کند.
- اندروید: اعلان قدیمی «جفت کردن اشکال‌زدایی بی‌سیم» وقتی همه‌چیز وصل است پاک می‌شود.

## 1.3.1 — 2026-11-30

- پیامک تازه بلافاصله به آیفون می‌رسد (قبلاً گاهی تا ۱۰ ثانیه طول می‌کشید، چون آیفونِ در پس‌زمینه بیدار نمی‌شد).
- پیامی که در آیفون می‌خوانید یا حذف می‌کنید، اعلانش از اندروید هم پاک می‌شود (اجازه‌اش یک‌بار خودکار گرفته می‌شود).
- آیفون: اعلان «از گوشی اندروید دور شدید» و «سیگنال ضعیف» در هر زمان، و «دوباره وصل شد» بعد از برگشتن؛ در «اتصال» قابل خاموش کردن است.
- آیفون: صفحهٔ «پیام جدید» نو شد: «به:» با نام مخاطب، عکس مخاطب‌ها، گفتگوهای اخیر، استیکر و انتخاب سیم‌کارت.
- اندروید: صفحه‌کلید و تماس‌های اخیر از نو طراحی شد (فاصله از بالای صفحه، دکمه‌ها با حروف، تماس سبز، فهرست اخیر با دکمهٔ تماس).
- آیفون: اتصال دیگر هر چند دقیقه یک لحظه قطع و وصل نمی‌شود (هنگام بیدار شدن برنامه اشتباهاً «گیر کرده» حساب می‌شد).
- گزارش اندروید با نام REGISTER.

## 1.3.0 — 2026-11-30

تازه‌های سازندهٔ اصلی (۱.۳.۱ و ۱.۳.۲) به REGISTER اضافه شد:

- تماس‌ها: تماسی که تمام شده دیگر «در حال انجام» نمی‌ماند؛ یک تماس بی‌صدا دیگر صدای تماس‌های بعدی را قطع نمی‌کند؛ بعد از بسته شدن ناگهانی برنامه، صدای تماس اندروید برمی‌گردد؛ آیفون بعد از وصل شدن دوباره، فهرست تماس‌ها را با اندروید یکی می‌کند.
- اندروید: صفحهٔ تماس کامل (بی‌صدا، صفحه‌کلید، نگه‌داشتن، بلندگو، تماس دوم)، صفحه‌کلید و تماس‌های اخیر (در صفحهٔ اصلی: «صفحه‌کلید و تماس‌های اخیر»)، و اعلان تماس بی‌پاسخ با دکمهٔ «تماس دوباره».
- آیفون (پیام‌ها): «همه خوانده شد»، فیلتر «خوانده‌نشده»، انتخاب متن، بازارسال، انتخاب و حذف چند پیام، و واکنش (با دو بار زدن روی پیام).
- آیفون: وارد کردن مخاطبین آیفون به اندروید.
- اندروید: کد شمارش معکوس صفحهٔ جفت کردن برنامه را می‌بست؛ درست شد.

## 1.2.3 — 2026-11-30

- اندروید: در یک تماس، رمزگذار صدا (OPUS) گاهی خطای داخلی می‌داد و کل برنامه بسته می‌شد؛ اتصال قطع می‌شد و اعلان تماس می‌ماند. حالا آن تکهٔ صدا رد می‌شود و تماس ادامه پیدا می‌کند.
- اندروید: اعلان «تماس در حال انجام» بعد از تمام شدن تماس (یا بسته شدن برنامه) پاک می‌شود.
- آیفون: اعلان پیامک‌ها با خواندن گفتگو در آیفون یا اندروید پاک می‌شود؛ اعلان تماس‌های بی‌پاسخ با باز کردن «اخیر».
- آیفون: «گزارش اتصال» به‌صورت فایل .txt فرستاده می‌شود (در تلگرام چیزی نمی‌رسید).

## 1.2.2 — 2026-11-29

- اندروید: بعد از یک تماس روی آیفون، اگر اتصال قطع بود و تماس بعدی را روی خود اندروید جواب می‌دادید، صدای شما نمی‌رفت تا گوشی ری‌استارت شود. حالا میکروفون اندروید آخر هر تماس آیفونی حتماً باز می‌شود.
- اندروید: اندازهٔ متن‌ها کوچک‌تر و یک‌دست.
- آیفون: خط‌های جداکنندهٔ ردیف‌ها (جهت صفحه دوبار تنظیم می‌شد).
- آیفون: «بازنشانی کامل برنامه» پایین بخش اتصال هم هست.

## 1.2.1 — 2026-11-28

- اندروید: وقتی «صفحهٔ تماس روی اندروید هم باز شود» خاموش بود، برنامه با شروع هر تماس بسته می‌شد و تماس روی آیفون برقرار نمی‌شد. درست شد.
- آیفون: گفتگوها با یک لمس باز می‌شوند (در حالت انتخاب گیر نمی‌کنند).
- آیفون: کیبورد در بخش «اتصال» با اسکرول یا دکمهٔ «تمام» بسته می‌شود.
- آیفون: خط‌های جداکنندهٔ ردیف‌ها کامل کشیده می‌شوند.
- هر دو: دکمهٔ «بازنشانی کامل برنامه» در بخش پیشرفته.
- اندروید: گزارش اتصال هم مثل گزارش مشکل به‌صورت فایل فرستاده می‌شود. اگر برنامه بسته شود، علتش در گزارش ثبت می‌شود.

## 1.2.0 — 2026-11-28

- اندروید: طراحی تازه. کارت وضعیت در بالا، راه‌اندازی بعد از کامل شدن در یک خط، ردیف‌های تنظیمات با آیکون رنگی که هر کدام صفحهٔ خودش را باز می‌کند، متن‌های یک‌خطی و مرتب، صفحهٔ تماس تازه.
- اندروید: بررسی خودکار آپدیت روزانه به‌طور پیش‌فرض روشن است.
- آیفون: بررسی آپدیت از GITHUB (هر هفته خودکار)، نشان «۱» روی تب پیوند، دانلود نسخهٔ جدید و باز کردن FEATHER.
- آیفون: سابقهٔ تماس روزبه‌روز، تماس‌های پشت‌سرهم در یک خط با تعداد، انتخاب چندتایی برای حذف.
- آیفون: انتخاب چندتایی گفتگوها (خوانده‌شده یا حذف)، پیام‌های ستاره‌دار، هشدار شارژ کم اندروید.
- همهٔ کلمه‌های انگلیسی با حروف بزرگ، از جمله نام گوشی‌ها و سیم‌کارت‌ها.

## 1.1.0 — 2026-11-28

- انتخاب زبان در هر دو برنامه: فارسی یا ENGLISH (با حروف بزرگ).
- انتخاب ظاهر در هر دو برنامه: مثل گوشی، روشن یا تیره.
- آیفون: نوار «اندروید دور است» وقتی سیگنال بلوتوث ضعیف است و «به اندروید وصل نیست» وقتی اتصال قطع است.
- آیفون: استیکر در پیام‌ها؛ پیامی که فقط ایموجی است بزرگ و بدون حباب نشان داده می‌شود.
- آیفون: گفتگوهایی که گاهی خالی باز می‌شدند (مثل پیام بانک) درست شد.
- اندروید: ظاهر تازه با بخش‌های مرتب به سبک آیفون.
- متن‌های فارسی و انگلیسی کوتاه‌تر و ساده‌تر.
- اصلاحات نسخه‌های ۱.۲.۶ تا ۱.۳.۰ پروژهٔ اصلی: اتصال پایدارتر هنگام تماس، بوق اشغال و خطا، لرزش کوتاه وقتی طرف جواب می‌دهد، پیامک‌های چندبخشی، و آپدیت از داخل برنامهٔ اندروید.

## 1.0.0 — 2026-11-28

اولین نسخهٔ پایدار REGISTER.

- کلمه‌های انگلیسی در هر دو برنامه با حروف بزرگ (WI-FI، VPN، USB و…).
- آیفون: اعداد فارسی و تاریخ شمسی در پیام‌ها، سابقهٔ تماس و مدت تماس.
- آیفون: توضیح‌ها راست‌چین و هم‌تراز (همهٔ خط‌ها هم‌اندازه).
- همهٔ اصلاحات نسخه‌های آزمایشی: بلندگو، ظاهر مرتب اندروید، حالت روشن و تیره، بخش‌های «پیشرفته» و «درباره»، آپدیت بدون حذف برنامه.

## 1.0.0-beta.2 — 2026-11-27

- آیفون: دکمهٔ بلندگو حالا درست خاموش و روشن می‌شود.
- اندروید: صفحهٔ اصلی مرتب‌تر؛ متن‌ها راست‌چین و هم‌تراز، دکمه‌ها زیر متن، کارت «اتصال آیفون» جمع‌وجور.
- اندروید: حالت روشن و تیره همراه با تنظیم گوشی.
- هر دو: بخش «پیشرفته» برای گزینه‌های فنی، بخش «درباره» با نسخهٔ برنامه و دکمهٔ «بررسی آپدیت».
- متن‌ها کوتاه‌تر، اعداد فارسی، رفع غلط‌های املایی و انگلیسی‌های باقی‌مانده.
- آپدیت‌های بعدی بدون حذف برنامه نصب می‌شوند (با کلید امضای ثابت).

## 1.0.0-beta.1 — 2026-11-27

FIRST REGISTER RELEASE.

- iPhone: the speaker stays on when iOS resets the call's audio category mid-call (it fell back to the earpiece by
  itself after a few seconds).

- The app is called REGISTER on both phones, with its own icon (a SIM card with signal waves).
- iPhone and Android: every text in Persian, right to left, in the Vazirmatn typeface (SIL Open Font License),
  whatever the phone's language, scaled to line up with the system text.
- iPhone: it follows the iPhone's light or dark mode
  and uses the iPhone's blue, like the Phone and Messages apps. The call screen is dark grey like the iPhone's own.
- Release files are named REGISTER-Android, REGISTER-iPhone and REGISTER-Client.
- Android phone, Samsung with a Qualcomm chip (Galaxy A73): during a call taken on the iPhone, the earpiece and the
  microphone are muted with Qualcomm's own device mutes (mixer controls; the iPhone's voice is mixed in after them),
  put back every 150 ms because One UI undoes them when the screen turns off. Before, the far end was heard from the
  Android phone and its microphone stayed in the call.

- Android phone: a call taken on the phone itself turns the screen off when the phone is held to the ear (proximity
  sensor), as the stock dialer does. Not while the speaker, a headset or Bluetooth is on, or the call is on the iPhone.
