import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const channel = MethodChannel('waxx/launcher');
const accents = [Color(0xFFFFC53D), Color(0xFF5EE6C5), Color(0xFFFF7AA2), Color(0xFF8FB4FF)];
const ink = Color(0xFF000000);

void main() => runApp(MaterialApp(
      title: 'WAXX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink),
      home: const Home(),
    ));

class AppInfo {
  AppInfo(this.name, this.id, this.icon);
  final String name, id;
  final Uint8List icon;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  List<AppInfo> apps = [];
  List<String> favs = [];
  bool h24 = false, drawer = false;
  int accent = 0;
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

  Future<void> load() async {
    final prefs = await channel.invokeMapMethod<String, dynamic>('prefs') ?? {};
    final list = await channel.invokeListMethod<Map>('apps') ?? [];
    if (!mounted) return;
    setState(() {
      apps = [for (final a in list) AppInfo(a['name'], a['id'], a['icon'])]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      favs = (prefs['favs'] as String? ?? '').split(',').where((s) => s.isNotEmpty).toList();
      h24 = prefs['h24'] == 'true';
      accent = int.tryParse(prefs['accent'] ?? '') ?? 0;
    });
  }

  void save(String key, Object value) => channel.invokeMethod('save', {'key': key, 'value': '$value'});

  void close() => setState(() {
        drawer = false;
        query = '';
      });

  void toggleFav(String id) {
    setState(() => favs.contains(id) ? favs.remove(id) : favs.add(id));
    save('favs', favs.join(','));
  }

  Widget tile(AppInfo a) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(a.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
        trailing: favs.contains(a.id) ? Icon(Icons.star, color: accents[accent], size: 18) : null,
        onTap: () {
          channel.invokeMethod('open', a.id);
          close();
        },
        onLongPress: () => toggleFav(a.id),
      );

  void settings() => showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF1B2854),
        builder: (_) => StatefulBuilder(
          builder: (_, refresh) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(title: Text('WAXX Settings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
              SwitchListTile(
                title: const Text('24-hour clock'),
                value: h24,
                onChanged: (v) {
                  setState(() => h24 = v);
                  refresh(() {});
                  save('h24', v);
                },
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                for (var i = 0; i < accents.length; i++)
                  IconButton(
                    tooltip: 'Colour ${i + 1}',
                    iconSize: 40,
                    icon: Icon(i == accent ? Icons.check_circle : Icons.circle, color: accents[i]),
                    onPressed: () {
                      setState(() => accent = i);
                      refresh(() {});
                      save('accent', i);
                    },
                  ),
              ]),
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: const Text('Set WAXX as default launcher'),
                onTap: () => channel.invokeMethod('defaultHome'),
              ),
            ]),
          ),
        ),
      );

  Widget home() {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final hour = h24 ? now.hour : (now.hour % 12 == 0 ? 12 : now.hour % 12);
    String two(int n) => n.toString().padLeft(2, '0');
    const big = TextStyle(fontSize: 80, height: 1, fontWeight: FontWeight.w200);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) {
          setState(() => drawer = true);
          load();
        }
      },
      onLongPress: settings,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${two(hour)}:${two(now.minute)}', style: big),
          const SizedBox(height: 12),
          Text('${days[now.weekday - 1]} ${now.day}/${now.month}', style: const TextStyle(fontSize: 18)),
          Expanded(
            child: ListView(
              primary: false,
              reverse: true,
              children: [for (final a in apps.reversed.where((a) => favs.contains(a.id))) tile(a)],
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () {
                setState(() => drawer = true);
                load();
              },
              child: Text('All apps', style: TextStyle(fontSize: 18, color: accents[accent])),
            ),
          ),
        ]),
      ),
    );
  }

  Widget appDrawer() {
    final shown = apps.where((a) => a.name.toLowerCase().contains(query.toLowerCase())).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            hintText: 'Search apps',
            prefixIcon: IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: close),
          ),
        ),
      ),
      Expanded(child: apps.isEmpty ? const Center(child: Text('Loading apps')) : ListView.builder(itemCount: shown.length, itemBuilder: (_, i) => tile(shown[i]))),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => close(),
        child: Scaffold(body: SafeArea(child: drawer ? appDrawer() : home())),
      );
}
