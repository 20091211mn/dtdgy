class_name I18n
extends RefCounted
## English (msgids) + Arabic translations, installed at runtime.

static var language := "en"

const AR := {
	"Play online": "العب أونلاين",
	"Cancel search": "إلغاء البحث",
	"Leaderboard": "قائمة المتصدرين",
	"Server address": "عنوان الخادم",
	"Connected as %s": "متصل باسم %s",
	"New game": "مباراة جديدة",
	"Game aborted": "أُلغيت المباراة",
	"Bullet": "رصاصة",
	"Blitz": "خاطف",
	"Rapid": "سريع",
	"Play vs computer": "العب ضد الكمبيوتر",
	"Computer": "الكمبيوتر",
	"Beginner": "مبتدئ",
	"Casual": "متوسط",
	"Strong": "قوي",
	"Computer is thinking...": "الكمبيوتر يفكر...",
	"Computer declined the draw": "رفض الكمبيوتر التعادل",
	"More": "المزيد",
	"Two players, one device": "لاعبان على جهاز واحد",
	"Play with friends": "العب مع الأصدقاء",
	"Game over": "انتهت المباراة",
	"Check for updates": "التحقق من التحديثات",
	"Accuracy": "الدقة",
	"Searching...": "جارٍ البحث...",
	"Brilliant": "رائعة",
	"Great": "ممتازة جدًا",
	"Best": "الأفضل",
	"Excellent": "ممتازة",
	"Good": "جيدة",
	"Book": "افتتاحية",
	"Inaccuracy": "غير دقيقة",
	"Mistake": "خطأ",
	"Miss": "فرصة ضائعة",
	"Blunder": "خطأ فادح",
	"Your name": "اسمك",
	"Play as White": "العب بالأبيض",
	"Play as Black": "العب بالأسود",
	"Random side": "جانب عشوائي",
	"Play on this device": "العب على هذا الجهاز",
	"Host LAN game": "استضافة لعبة LAN",
	"Join LAN game": "الانضمام للعبة LAN",
	"Host Bluetooth game": "استضافة لعبة بلوتوث",
	"Join Bluetooth game": "الانضمام للعبة بلوتوث",
	"No clock": "بدون ساعة",
	"Connect": "اتصال",
	"Back": "رجوع",
	"Flip": "قلب",
	"Draw": "تعادل",
	"Resign": "استسلام",
	"Menu": "القائمة",
	"Rematch": "إعادة المباراة",
	"Copy PGN": "نسخ PGN",
	"Review game": "مراجعة المباراة",
	"White": "الأبيض",
	"Black": "الأسود",
	"Host IP address, e.g. 192.168.1.20": "عنوان المضيف مثل 192.168.1.20",
	"Connection failed": "فشل الاتصال",
	"Could not start the server": "تعذر تشغيل الخادم",
	"Waiting for an opponent on your network...": "في انتظار خصم على شبكتك...",
	"Your address": "عنوانك",
	"Pick a game found on your network or type the host address.": "اختر لعبة وُجدت على شبكتك أو اكتب عنوان المضيف.",
	"Bluetooth needs an Android build with the ChessBluetooth plugin (see README).": "البلوتوث يحتاج نسخة أندرويد مع إضافة ChessBluetooth (راجع README).",
	"Waiting for an opponent over Bluetooth... Pair the devices first in system settings.": "في انتظار خصم عبر البلوتوث... اقرن الجهازين أولًا من إعدادات النظام.",
	"Tap the paired device that is hosting.": "اضغط على الجهاز المقترن الذي يستضيف.",
	"Connecting...": "جارٍ الاتصال...",
	"Invalid address": "عنوان غير صالح",
	"Connected. Waiting for the host to start...": "تم الاتصال. في انتظار بدء المضيف...",
	"Opponent connected.": "اتصل الخصم.",
	"Opponent disconnected": "انقطع اتصال الخصم",
	"Disconnected.": "انقطع الاتصال.",
	"%s wins by resignation": "فاز %s بالاستسلام",
	"%s wins on time": "فاز %s بالوقت",
	"Your opponent offers a draw. Accept?": "خصمك يعرض التعادل. هل تقبل؟",
	"Draw agreed": "تم الاتفاق على التعادل",
	"Draw declined": "تم رفض التعادل",
	"Your opponent wants a rematch": "خصمك يريد إعادة المباراة",
	"Checkmate! %s wins": "كش مات! فاز %s",
	"Stalemate - draw": "تعادل بالجمود",
	"Draw by insufficient material": "تعادل لعدم كفاية القطع",
	"Draw by the 50-move rule": "تعادل بقاعدة الخمسين حركة",
	"Draw by threefold repetition": "تعادل بتكرار الوضع ثلاث مرات",
	"Do you want to resign?": "هل تريد الاستسلام؟",
	"Agree to a draw?": "الموافقة على التعادل؟",
	"Draw offer sent": "تم إرسال عرض التعادل",
	"Rematch requested": "تم طلب إعادة المباراة",
	"Leave the game? It counts as a loss in online games.": "مغادرة اللعبة؟ تُحسب خسارة في الألعاب عبر الشبكة.",
	"PGN copied": "تم نسخ PGN",
	"Tap or drag a piece to move. Use the arrows to review the game.": "اضغط على قطعة أو اسحبها لتحريكها. استخدم الأسهم لمراجعة المباراة.",
	"Analyzing...": "جارٍ التحليل...",
	"Best was": "الأفضل كان",
	"is brilliant": "حركة رائعة",
	"is a great move": "حركة ممتازة جدًا",
	"is the best move": "هي أفضل حركة",
	"is excellent": "حركة ممتازة",
	"is good": "حركة جيدة",
	"is a book move": "حركة من الافتتاحيات",
	"is an inaccuracy": "حركة غير دقيقة",
	"is a mistake": "خطأ",
	"is a miss": "فرصة ضائعة",
	"is a blunder": "خطأ فادح",
}


static func default_language() -> String:
	return "ar" if OS.get_locale_language() == "ar" else "en"


static func install() -> void:
	var t := Translation.new()
	t.locale = "ar"
	for k in AR:
		t.add_message(k, AR[k])
	TranslationServer.add_translation(t)


static func set_language(lang: String) -> void:
	language = lang
	TranslationServer.set_locale(lang)
