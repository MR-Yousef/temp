import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const en = {'مصاريفي': 'My Expenses', 'اليوم': 'Today', 'الشهر': 'Month', 'الدفاتر': 'Profiles', 'أنواع المصروف': 'Expense types', 'اللغة': 'Language',
  'المبلغ': 'Amount', 'نوع المصروف': 'Type', 'ملاحظات': 'Notes', 'حفظ': 'Save', 'إضافة': 'Add', 'اسم جديد': 'New name', 'ميزانية الشهر': 'Monthly budget',
  'المتبقي': 'Remaining', 'تجاوزت الميزانية': 'Over budget by', 'مجموع الشهر': 'Month total', 'لا توجد مصاريف': 'No expenses', 'تأكيد الحذف': 'Confirm delete',
  'طعام': 'Food', 'مواصلات': 'Transport', 'سكن': 'Housing', 'فواتير': 'Bills', 'صحة': 'Health', 'تسوق': 'Shopping', 'أخرى': 'Other', 'شخصي': 'Personal'};
const defaultCats = ['طعام', 'مواصلات', 'سكن', 'فواتير', 'صحة', 'تسوق', 'أخرى'];
final lang = ValueNotifier('ar');
String t(String s) => lang.value == 'en' ? en[s] ?? s : s;
String fmt(double n) => n.toStringAsFixed(n == n.roundToDouble() ? 0 : 2);
String ymd(DateTime d) => d.toIso8601String().substring(0, 10);
double? parse(String s) {
  const digits = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) { s = s.replaceAll(digits[i], '$i'); }
  return double.tryParse(s.replaceAll('٫', '.').replaceAll(',', '.'));
}
double total(Iterable items) => items.fold(0.0, (s, x) => s + (x['amount'] as num));
Map<String, dynamic> profile(String name) => {'name': name, 'budget': 0, 'items': <dynamic>[], 'cats': <dynamic>[...defaultCats]};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('store');
  final Map<String, dynamic> store = raw == null ? {'lang': 'ar', 'active': 0, 'profiles': <dynamic>[profile('شخصي')]} : jsonDecode(raw);
  lang.value = store['lang'];
  runApp(ValueListenableBuilder(
    valueListenable: lang,
    builder: (_, code, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(code),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF312E81)),
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF312E81), brightness: Brightness.dark),
      home: Home(prefs, store),
    ),
  ));
}

class Home extends StatefulWidget {
  const Home(this.prefs, this.store, {super.key});
  final SharedPreferences prefs;
  final Map<String, dynamic> store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  DateTime day = DateTime.now();
  Map<String, dynamic> get store => widget.store;
  List get profiles => store['profiles'];
  Map get data => profiles[store['active']];
  List get items => data['items'];
  List get cats => data['cats'];

  void save([VoidCallback? change]) {
    setState(() => change?.call());
    widget.prefs.setString('store', jsonEncode(store));
  }

  Future<void> expenseForm([Map? x]) async {
    final amount = TextEditingController(text: x == null ? '' : fmt((x['amount'] as num).toDouble()));
    final note = TextEditingController(text: x?['note'] ?? '');
    String cat = x?['cat'] ?? cats.first;
    await showDialog(context: context, builder: (c) => AlertDialog(
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amount, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('المبلغ'))),
        DropdownButtonFormField<String>(
          initialValue: cat,
          decoration: InputDecoration(labelText: t('نوع المصروف')),
          items: [for (final String k in <dynamic>{...cats, cat}) DropdownMenuItem(value: k, child: Text(t(k)))],
          onChanged: (v) => cat = v!,
        ),
        TextField(controller: note, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: t('ملاحظات'))),
      ]),
      actions: [FilledButton(child: Text(t('حفظ')), onPressed: () {
        final v = parse(amount.text);
        if (v == null || v <= 0) return;
        final entry = {'amount': v, 'cat': cat, 'note': note.text.trim(), 'date': x?['date'] ?? ymd(day)};
        save(() => x == null ? items.add(entry) : x.addAll(entry));
        Navigator.pop(c);
      })],
    ));
  }

  void editList(String title, List<String> Function() names, void Function(String) add, void Function(int, String) rename, void Function(int) remove) {
    final input = TextEditingController();
    int? editing, armed;
    showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, refresh) {
      final list = names();
      return AlertDialog(
        scrollable: true,
        title: Row(children: [Expanded(child: Text(t(title))), IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c))]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < list.length; i++)
            Row(children: [
              Expanded(child: Text(t(list[i]))),
              IconButton(icon: const Icon(Icons.edit), onPressed: () => refresh(() { editing = i; input.text = t(list[i]); })),
              if (list.length > 1)
                IconButton(
                  tooltip: armed == i ? t('تأكيد الحذف') : null,
                  color: Theme.of(c).colorScheme.error,
                  icon: Icon(armed == i ? Icons.delete_forever : Icons.delete_outline),
                  onPressed: () => refresh(() {
                    if (armed != i) { armed = i; return; }
                    save(() => remove(i));
                    armed = editing = null;
                    input.clear();
                  }),
                ),
            ]),
          TextField(controller: input, decoration: InputDecoration(labelText: t('اسم جديد'))),
          const SizedBox(height: 8),
          FilledButton(child: Text(t(editing == null ? 'إضافة' : 'حفظ')), onPressed: () => refresh(() {
            final n = input.text.trim();
            if (n.isEmpty || list.any((e) => e == n || t(e) == n)) return;
            save(() => editing == null ? add(n) : rename(editing!, n));
            editing = armed = null;
            input.clear();
          })),
        ]),
      );
    }));
  }

  Widget heading(String title, VoidCallback onEdit) => ListTile(
    title: Text(t(title), style: const TextStyle(fontWeight: FontWeight.bold)),
    trailing: IconButton(icon: const Icon(Icons.edit), onPressed: onEdit),
  );

  Widget drawer() => Drawer(child: SafeArea(child: ListView(children: [
    Align(alignment: AlignmentDirectional.centerEnd, child: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
    heading('الدفاتر', () => editList('الدفاتر',
      () => [for (final p in profiles) p['name'] as String],
      (n) => profiles.add(profile(n)),
      (i, n) => profiles[i]['name'] = n,
      (i) {
        profiles.removeAt(i);
        if (i < store['active'] || store['active'] >= profiles.length) store['active'] = store['active'] > 0 ? store['active'] - 1 : 0;
      })),
    for (var i = 0; i < profiles.length; i++)
      ListTile(title: Text(t(profiles[i]['name'])), selected: i == store['active'], onTap: () { save(() => store['active'] = i); Navigator.pop(context); }),
    const Divider(),
    heading('أنواع المصروف', () => editList('أنواع المصروف',
      () => List<String>.from(cats),
      (n) => cats.add(n),
      (i, n) { for (final x in items) { if (x['cat'] == cats[i]) x['cat'] = n; } cats[i] = n; },
      (i) => cats.removeAt(i))),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Wrap(spacing: 6, children: [for (final k in cats) Chip(label: Text(t(k)))])),
    const Divider(),
    ListTile(title: Text(t('اللغة'), style: const TextStyle(fontWeight: FontWeight.bold))),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: OutlinedButton(
      child: Text(lang.value == 'ar' ? 'English' : 'العربية'),
      onPressed: () { save(() => store['lang'] = lang.value == 'ar' ? 'en' : 'ar'); lang.value = store['lang']; },
    )),
  ])));

  Widget header(String label, double sum, [String sub = '']) => Card(
    color: const Color(0xFF312E81),
    child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        icon: const Icon(Icons.calendar_today), label: Text(label),
        onPressed: () async {
          final d = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(2020), lastDate: DateTime(2100));
          if (d != null) setState(() => day = d);
        },
      ),
      Text(fmt(sum), style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold)),
      if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: Colors.white70)),
    ])),
  );

  List<Widget> dayPage() {
    final list = items.where((x) => x['date'] == ymd(day)).toList();
    return [
      header(ymd(day), total(list)),
      if (list.isEmpty) ListTile(title: Text(t('لا توجد مصاريف'))),
      for (final x in list)
        Dismissible(
          key: ObjectKey(x),
          background: Container(color: Colors.red, child: const Icon(Icons.delete, color: Colors.white)),
          confirmDismiss: (_) => showDialog<bool>(context: context, builder: (c) => AlertDialog(
            title: Text(t('تأكيد الحذف')),
            actions: [
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c, false)),
              IconButton(icon: const Icon(Icons.check), onPressed: () => Navigator.pop(c, true)),
            ],
          )),
          onDismissed: (_) => save(() => items.remove(x)),
          child: Card(child: ListTile(
            title: Text(t(x['cat'])),
            subtitle: x['note'] == '' ? null : Text(x['note']),
            trailing: Text(fmt((x['amount'] as num).toDouble()), style: const TextStyle(fontSize: 18)),
            onTap: () => expenseForm(x),
          )),
        ),
    ];
  }

  List<Widget> monthPage() {
    final month = ymd(day).substring(0, 7);
    final list = items.where((x) => (x['date'] as String).startsWith(month)).toList();
    final sum = total(list), budget = (data['budget'] as num).toDouble();
    final sub = budget == 0 ? t('مجموع الشهر') : '${t(sum > budget ? 'تجاوزت الميزانية' : 'المتبقي')} ${fmt((budget - sum).abs())}';
    Widget group(String key, String Function(String) label) {
      final g = <String, double>{};
      for (final x in list) { g[x[key]] = (g[x[key]] ?? 0.0) + (x['amount'] as num); }
      final keys = g.keys.toList()..sort();
      return Card(child: Column(children: [
        for (final k in keys) ListTile(title: Text(label(k)), trailing: Text(fmt(g[k]!)), subtitle: LinearProgressIndicator(value: g[k]! / sum)),
      ]));
    }
    return [
      header(month, sum, sub),
      TextFormField(
        key: ValueKey('${store['active']} ${data['name']}'),
        initialValue: budget == 0 ? '' : fmt(budget),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: t('ميزانية الشهر'), border: const OutlineInputBorder()),
        onChanged: (v) => save(() => data['budget'] = parse(v) ?? 0),
      ),
      group('cat', t),
      group('date', (d) => d),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${t('مصاريفي')} - ${t(data['name'])}')),
    drawer: drawer(),
    body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: tab == 0 ? dayPage() : monthPage()),
    floatingActionButton: tab == 0 ? FloatingActionButton(onPressed: expenseForm, child: const Icon(Icons.add)) : null,
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: [
        NavigationDestination(icon: const Icon(Icons.today), label: t('اليوم')),
        NavigationDestination(icon: const Icon(Icons.calendar_month), label: t('الشهر')),
      ],
    ),
  );
}
