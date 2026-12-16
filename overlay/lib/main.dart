import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const channel = MethodChannel('waxx/launcher');
final theme = ValueNotifier<int>(0);
const backgrounds = [Colors.black, Color(0xFF1C1C1E), Colors.white];

void main() => runApp(ValueListenableBuilder<int>(
      valueListenable: theme,
      builder: (_, t, __) => MaterialApp(
        title: 'WAXX',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: t == 2 ? Brightness.light : Brightness.dark),
          scaffoldBackgroundColor: backgrounds[t],
        ),
        home: const Home(),
      ),
    ));

class AppInfo {
  AppInfo(this.name, this.id);
  final String name, id;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  List<AppInfo> apps = [];
  Set<String> favs = {}, hidden = {}, mindful = {};
  bool h24 = false, swipeDown = true, holdApps = false, drawer = false;
  int align = 0;
  double size = 24;
  bool showDate = true;
  String query = '';
  DateTime now = DateTime.now();
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => now = DateTime.now()));
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Set<String> ids(Object? v) => '${v ?? ''}'.split(',').where((s) => s.isNotEmpty).toSet();

  Future<void> load() async {
    final p = await channel.invokeMapMethod<String, dynamic>('prefs') ?? {};
    final list = await channel.invokeListMethod<Map>('apps') ?? [];
    if (!mounted) return;
    setState(() {
      apps = [for (final a in list) AppInfo(a['name'], a['id'])]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      favs = ids(p['favs']);
      hidden = ids(p['hidden']);
      mindful = ids(p['mindful']);
      h24 = p['h24'] == 'true';
      swipeDown = p['swipeDown'] != 'false';
      holdApps = p['holdApps'] == 'true';
      align = int.tryParse('${p['align']}') ?? 0;
      size = (double.tryParse('${p['size']}') ?? 24).clamp(16, 36).toDouble();
      showDate = p['showDate'] != 'false';
      theme.value = int.tryParse('${p['theme']}') ?? 0;
    });
  }

  void save(String key, Object value) =>
      channel.invokeMethod('save', {'key': key, 'value': value is Set ? value.join(',') : '$value'});

  void toggle(Set<String> set, String key, String id) {
    setState(() => set.contains(id) ? set.remove(id) : set.add(id));
    save(key, set);
  }

  void showDrawer() {
    setState(() => drawer = true);
    load();
  }

  void close() => setState(() {
        drawer = false;
        query = '';
      });

  Future<void> open(AppInfo a) async {
    if (mindful.contains(a.id)) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Open ${a.name}?'),
          content: TweenAnimationBuilder<double>(
            tween: Tween(begin: 3, end: 0),
            duration: const Duration(seconds: 3),
            builder: (_, v, __) => v > 0
                ? Text('Take a breath. ${v.ceil()}')
                : TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Open app')),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel'))],
        ),
      );
      if (go != true) return;
    }
    channel.invokeMethod('open', a.id);
    close();
  }

  void options(AppInfo a) => showModalBottomSheet(
        context: context,
        builder: (c) {
          Widget item(String label, Set<String> set, String key) => ListTile(
                title: Text(label),
                onTap: () {
                  toggle(set, key, a.id);
                  Navigator.pop(c);
                },
              );
          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              item(favs.contains(a.id) ? 'Remove from home' : 'Add to home', favs, 'favs'),
              item(hidden.contains(a.id) ? 'Unhide' : 'Hide app', hidden, 'hidden'),
              item(mindful.contains(a.id) ? 'Remove mindful pause' : 'Add mindful pause', mindful, 'mindful'),
            ]),
          );
        },
      );

  Widget tile(AppInfo a) => InkWell(
        onTap: () => open(a),
        onLongPress: () => options(a),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(a.name,
              textAlign: [TextAlign.left, TextAlign.center, TextAlign.right][align],
              style: TextStyle(fontSize: size, fontWeight: FontWeight.w300)),
        ),
      );

  void push(String title, List<Widget> Function(VoidCallback) rows) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StatefulBuilder(
            builder: (_, refresh) => Scaffold(
              appBar: AppBar(title: Text(title)),
              body: ListView(children: rows(() => refresh(() {}))),
            ),
          ),
        ),
      );

  void picker(String title, Set<String> set, String key) => push(
      title,
      (refresh) => [
            for (final a in apps)
              CheckboxListTile(
                title: Text(a.name),
                value: set.contains(a.id),
                onChanged: (_) {
                  toggle(set, key, a.id);
                  refresh();
                },
              )
          ]);

  Widget toggleRow(String label, bool value, String key, void Function(bool) set, VoidCallback refresh) => SwitchListTile(
        title: Text(label),
        value: value,
        onChanged: (v) {
          setState(() => set(v));
          save(key, v);
          refresh();
        },
      );

  Widget choice(String label, List<String> names, int value, String key, void Function(int) set, VoidCallback refresh) => ListTile(
        title: Text(label),
        subtitle: Wrap(spacing: 8, children: [
          for (var i = 0; i < names.length; i++)
            ChoiceChip(
              label: Text(names[i]),
              selected: i == value,
              onSelected: (_) {
                setState(() => set(i));
                save(key, i);
                refresh();
              },
            ),
        ]),
      );

  void settings() => push(
      'WAXX Settings',
      (refresh) => [
            choice('Theme', ['Black', 'Grey', 'White'], theme.value, 'theme', (i) => theme.value = i, refresh),
            choice('Text alignment', ['Left', 'Centre', 'Right'], align, 'align', (i) => align = i, refresh),
            ListTile(
              title: Text('Font size: ${size.round()}'),
              subtitle: Slider(
                min: 16,
                max: 36,
                divisions: 10,
                value: size,
                onChanged: (v) {
                  setState(() => size = v);
                  refresh();
                },
                onChangeEnd: (v) => save('size', v),
              ),
            ),
            toggleRow('Show date', showDate, 'showDate', (v) => showDate = v, refresh),
            toggleRow('24-hour clock', h24, 'h24', (v) => h24 = v, refresh),
            ListTile(title: const Text('Home apps'), onTap: () => picker('Home apps', favs, 'favs')),
            ListTile(title: const Text('Hidden apps'), onTap: () => picker('Hidden apps', hidden, 'hidden')),
            ListTile(title: const Text('Mindful pause'), onTap: () => picker('Mindful pause', mindful, 'mindful')),
            toggleRow('Swipe down for notifications', swipeDown, 'swipeDown', (v) => swipeDown = v, refresh),
            toggleRow('Long press opens all apps', holdApps, 'holdApps', (v) => holdApps = v, refresh),
            ListTile(title: const Text('Set default launcher'), onTap: () => channel.invokeMethod('defaultHome')),
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('WAXXZ0\nPowered by WAXX', textAlign: TextAlign.center, style: TextStyle(letterSpacing: 3)),
            ),
          ]);

  Widget home() {
    final hour = h24 ? now.hour : (now.hour % 12 == 0 ? 12 : now.hour % 12);
    final time = '$hour:${now.minute.toString().padLeft(2, '0')}';
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) showDrawer();
        if (v > 200 && swipeDown) channel.invokeMethod('notifications');
      },
      onLongPress: () => holdApps ? showDrawer() : settings(),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('WAXXZ0', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 4)),
            IconButton(tooltip: 'WAXX Settings', icon: const Icon(Icons.tune), onPressed: settings),
          ]),
          Text(time, textAlign: TextAlign.center, style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w200)),
          if (showDate) Text('${days[now.weekday - 1]} ${now.day}/${now.month}', textAlign: TextAlign.center),
          const SizedBox(height: 32),
          Expanded(
            child: ListView(
              primary: false,
              children: [for (final a in apps.where((a) => favs.contains(a.id))) tile(a)],
            ),
          ),
          TextButton(onPressed: showDrawer, child: const Text('All apps')),
        ]),
      ),
    );
  }

  Widget appDrawer() {
    final shown = apps.where((a) => !hidden.contains(a.id) && a.name.toLowerCase().contains(query.toLowerCase())).toList();
    return Column(children: [
      TextField(
        onChanged: (v) => setState(() => query = v),
        decoration: InputDecoration(
          hintText: 'Search WAXX',
          prefixIcon: IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: close),
        ),
      ),
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          itemCount: shown.length,
          itemBuilder: (_, i) => SizedBox(width: double.infinity, child: tile(shown[i])),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => close(),
        child: Scaffold(body: SafeArea(child: drawer ? appDrawer() : home())),
      );
}
