# مساعد ميلو الشخصي (iOS)

تطبيق سكرتير شخصي بـ SwiftUI: مهام وشغل، منبه بأزرار رد من التنبيه، عادات، دايت، مفكرة، مواعيد، مقترحات يومية من غير ذكاء اصطناعي، ومؤقت تركيز. كل البيانات على الموبايل بس.

## التحميل
آخر نسخة دايماً هنا: https://github.com/ahmedmelo/personal-secretary-ios/releases/download/latest/MeloAssistant.ipa

## البناء
كل push على `main` بيبني ملف `MeloAssistant.ipa` غير موقّع على GitHub Actions (تبويب **Actions** ← آخر تشغيل ← **Artifacts**).

## التثبيت (ويندوز + Sideloadly)
1. نزّل iTunes و iCloud من موقع Apple (مش Microsoft Store)، ونزّل Sideloadly.
2. وصّل الآيفون بالكابل واعمل Trust.
3. اسحب `MeloAssistant.ipa` جوه Sideloadly، اكتب Apple ID بتاعك، ودوس Start.
4. على الآيفون: الإعدادات ← عام ← VPN وإدارة الأجهزة ← وثّق حسابك.
5. أول مرة بس: الإعدادات ← الخصوصية والأمان ← Developer Mode ← شغّله.

التوقيع المجاني بيخلص كل 7 أيام؛ التطبيق بيفكرك قبلها بيوم. التجديد = نفس الخطوات، والبيانات مش بتتمسح.

## التطوير
المشروع بيتولد بـ [XcodeGen](https://github.com/yonaskolb/XcodeGen) من `project.yml`.
