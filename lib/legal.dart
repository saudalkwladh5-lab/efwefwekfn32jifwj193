import 'package:material_ui/material_ui.dart';

// fill these two before giving the game to players
const ownerName = 'مطوّر PHANTOM AR';
const contactEmail = 'CONTACT_EMAIL';
const _date = '27 ديسمبر 2026';

const _terms = <(String, String)>[
  ('القبول', 'باستعمالك لعبة PHANTOM AR توافق على هذه الشروط. إن لم توافق فلا تستعمل اللعبة.'),
  ('العمر', 'يجب أن يكون عمر اللاعب فوق 18 سنة. من لم يتجاوز 18 سنة لا يجوز له استعمال اللعبة.'),
  ('تحذير السلامة', 'ممنوع اللعب في الشارع أو الطرق أو مواقف السيارات. يجب اللعب داخل البيت وفي مكان آمن. ننصح بعدم الركض أثناء اللعب. أبعد ما قد تتعثر به، وابتعد عن السلالم والشرفات والنوافذ، ولا تلعب أثناء القيادة. انتبه لمن حولك ولا تصوّر أحداً دون إذنه، وتوقف إذا شعرت بدوار أو تعب.'),
  ('الحساب', 'يمكنك اللعب ضيفاً أو بحساب Google. أنت مسؤول عن حسابك. تقدم الضيف محفوظ على الجهاز وقد يضيع عند حذف اللعبة.'),
  ('العملات والحظ', 'عملات PA والعناصر افتراضية، لا تُباع ولا تُستبدل بمال ولا قيمة نقدية لها. نسب جوائز العجلة: 20 (30%)، 50 (30%)، 100 (25%)، 200 (10%)، 500 (5%). والصندوق: 100 (40%)، 200 (35%)، 400 (20%)، 1000 (5%).'),
  ('الممنوع', 'الغش، أو تعديل اللعبة، أو استغلال الأخطاء، أو مهاجمة الخوادم. ويجوز إيقاف الحساب المخالف.'),
  ('الخدمة', 'تقدَّم اللعبة كما هي، وقد تتغير أو تتوقف أو تتطلب تحديثاً. ولا يحدّ هذا من أي حق يمنحه لك القانون.'),
  ('التعديلات', 'قد نعدّل الشروط، ونغيّر التاريخ أعلاه عند ذلك.'),
];

const _privacy = <(String, String)>[
  ('ما نجمعه عند الدخول بـGoogle', 'اسمك وبريدك وصورة حسابك ومعرّف الحساب. لا نحصل على كلمة مرورك.'),
  ('بيانات اللعب', 'رصيدك وعناصرك وسجل العمليات واللعب في العجلة والصندوق، وسجلات أمنية لمنع الغش.'),
  ('على جهازك فقط', 'اسم اللاعب والمستوى والخبرة والإعدادات واختيار الدخول كضيف.'),
  ('الكاميرا', 'تُستعمل لعرض الواقع المعزز ومعالجته على جهازك. لا نسجّل صورها ولا نرسلها إلى خوادمنا.'),
  ('لماذا', 'لتشغيل حسابك وحفظ رصيدك وحماية اللعبة. لا نبيع بياناتك ولا نعرض إعلانات.'),
  ('من يعالجها', 'Supabase لاستضافة الحسابات وقاعدة البيانات، وGoogle لتسجيل الدخول. وقد تُعالج خارج بلدك.'),
  ('المدة وحقوقك', 'نحتفظ بالبيانات ما دام حسابك قائماً. يمكنك طلب الاطلاع عليها أو تصحيحها أو حذف حسابك وبياناته بمراسلتنا.'),
  ('العمر', 'اللعبة لمن هم فوق 18 سنة فقط. ولا نجمع عن قصد بيانات من هم دون ذلك، ونحذفها إذا علمنا بها.'),
];

void openLegal(BuildContext context, {required bool terms}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
        builder: (_) => Scaffold(
              backgroundColor: const Color(0xFF0E2046),
              body: SafeArea(
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                    Align(
                        alignment: Alignment.centerRight,
                        child: Builder(
                            builder: (c) => IconButton.filled(
                                onPressed: () => Navigator.pop(c), icon: const Icon(Icons.arrow_back)))),
                    Text(terms ? 'الشروط والأحكام' : 'سياسة الخصوصية',
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                    for (final (title, body) in [
                      ...(terms ? _terms : _privacy),
                      ('التواصل', '$ownerName\n$contactEmail\nآخر تحديث: $_date'),
                    ]) ...[
                      const SizedBox(height: 14),
                      Text(title,
                          style: const TextStyle(color: Color(0xFF38D6FF), fontSize: 17, fontWeight: FontWeight.bold)),
                      Text(body, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.6)),
                    ],
                  ]),
                ),
              ),
            )));
